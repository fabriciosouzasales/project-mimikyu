import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  type DeletionCheck,
  afterDeleteHref,
  classifyDeleteFailure,
  deleteConfirmed,
  deleteEffects,
  deleteFailureMessage,
  deleteFailureRefreshesCheck,
  deletionBlockerMessage,
  deletionBlockers,
} from "./collection-lifecycle.ts";

/**
 * V1-04 (correção da lacuna) — excluir coleção vazia pela 5039 `delete_collection` v1.4.
 * Simulações controladas: nenhuma coleção real é excluída; as recusas usam as mensagens
 * e hints exatos da função no LIVE.
 */

const ID = "9975cbe8-63e8-42ea-b01f-d328336a040b";
const empty: DeletionCheck = { cards: 0, binder: false, guestBinder: false, participants: 0, publicShowcase: false };

test("coleção vazia (qualquer tipo: Set, Master Set, Pokédex, Livre) é elegível", () => {
  assert.deepEqual(deletionBlockers(empty), []);
});

test("cartas, fichário e fichário compartilhado bloqueiam — cada um por si e juntos", () => {
  assert.deepEqual(deletionBlockers({ ...empty, cards: 3 }), ["has_cards"]);
  assert.deepEqual(deletionBlockers({ ...empty, binder: true }), ["has_binder"]);
  assert.deepEqual(deletionBlockers({ ...empty, guestBinder: true }), ["guest_binder"]);
  assert.deepEqual(deletionBlockers({ ...empty, cards: 1, binder: true, guestBinder: true }), ["has_cards", "has_binder", "guest_binder"]);
  // Fichário sem nenhuma carta em bolso continua bloqueando: bolso vazio não é critério.
  assert.deepEqual(deletionBlockers({ ...empty, cards: 0, binder: true }), ["has_binder"]);
});

test("participantes e vitrine pública não bloqueiam (decisão do proprietário), só entram na confirmação", () => {
  assert.deepEqual(deletionBlockers({ ...empty, participants: 4, publicShowcase: true }), []);
  const many = deleteEffects({ participants: 4, publicShowcase: true }).map((e) => e.text);
  assert.ok(many.some((e) => e.includes("as 4 pessoas que participam perdem o acesso")));
  assert.ok(many.some((e) => e.includes("vitrine pública")));
  assert.ok(deleteEffects({ participants: 1, publicShowcase: false }).some((e) => e.text.includes("a pessoa que participa perde o acesso")));
});

test("a confirmação diz: definitiva, apaga registros e histórico, encerra compartilhamento, não apaga cartas físicas", () => {
  const effects = deleteEffects({ participants: 0, publicShowcase: false });
  const text = effects.map((e) => e.text).join(" ");
  // Só a garantia sobre as cartas físicas é marcada como "mantido".
  assert.deepEqual(effects.filter((e) => e.kept).map((e) => e.text), ["Suas cartas físicas não são excluídas: continuam no seu acervo."]);
  assert.match(text, /definitiva/);
  assert.match(text, /não dá para desfazer/);
  assert.match(text, /registros da coleção/);
  assert.match(text, /histórico/);
  assert.match(text, /compartilhamento/);
  assert.match(text, /cartas físicas não são excluídas/);
});

test("motivos de bloqueio explicam o que fazer", () => {
  assert.match(deletionBlockerMessage("has_cards", { cards: 1 }), /Há 1 carta vinculada/);
  assert.match(deletionBlockerMessage("has_cards", { cards: 1200 }), /Há 1\.200 cartas/);
  assert.match(deletionBlockerMessage("has_binder", { cards: 0 }), /Desmonte o fichário/);
  assert.match(deletionBlockerMessage("guest_binder", { cards: 0 }), /Saia desse fichário/);
});

test("recusas da 5039 → motivos amigáveis (texto cru nunca chega à tela)", () => {
  assert.equal(classifyDeleteFailure("P0001", "authentication required"), "not_authenticated");
  assert.equal(classifyDeleteFailure("P0001", "collection not found or not owned by caller"), "not_found");
  assert.equal(classifyDeleteFailure("P0001", "collection has allocated physical cards — deallocate them before deleting"), "has_cards");
  assert.equal(classifyDeleteFailure("P0001", "collection has a digital binder — dismantle it before deleting", "BINDER_EXISTS"), "has_binder");
  assert.equal(classifyDeleteFailure("P0001", "qualquer", "BINDER_EXISTS"), "has_binder");
  assert.equal(classifyDeleteFailure("P0001", "collection uses a shared digital binder — detach it before deleting", "BINDER_GUEST"), "guest_binder");
  assert.equal(classifyDeleteFailure("23503", "update or delete on table \"collection\" violates foreign key constraint"), "dependencies");
  assert.equal(classifyDeleteFailure("42501", "permission denied for function delete_collection"), "not_authenticated");
  assert.equal(classifyDeleteFailure("22P02", "invalid input syntax for type uuid"), "invalid");
  assert.equal(classifyDeleteFailure("57014", "canceling statement due to statement timeout"), "unavailable");
  for (const reason of ["not_authenticated", "not_found", "has_cards", "has_binder", "guest_binder", "dependencies", "invalid", "unavailable"] as const) {
    const msg = deleteFailureMessage(reason);
    assert.ok(msg.length > 0 && !/collection|binder|auth|uuid/i.test(msg), reason);
  }
});

test("recusa por bloqueio relê a elegibilidade; sessão/indisponível não", () => {
  assert.equal(deleteFailureRefreshesCheck("has_cards"), true);
  assert.equal(deleteFailureRefreshesCheck("dependencies"), true);
  assert.equal(deleteFailureRefreshesCheck("not_authenticated"), false);
  assert.equal(deleteFailureRefreshesCheck("unavailable"), false);
});

test("sucesso só quando o banco devolve exatamente a linha desta coleção", () => {
  assert.equal(deleteConfirmed([{ id: ID }], ID), true);
  assert.equal(deleteConfirmed([{ id: ID.toUpperCase() }], ID), true);
  assert.equal(deleteConfirmed([], ID), false);
  assert.equal(deleteConfirmed(null, ID), false);
  assert.equal(deleteConfirmed([{ id: "00000000-0000-0000-0000-000000000000" }], ID), false);
  assert.equal(deleteConfirmed([{ id: ID }, { id: ID }], ID), false);
});

test("repetir depois de excluída: a 5039 responde 'not found' → mensagem de já excluída, sem sucesso", () => {
  const reason = classifyDeleteFailure("P0001", "collection not found or not owned by caller");
  assert.match(deleteFailureMessage(reason), /já ter sido excluída/);
});

test("destino depende da origem da navegação", () => {
  assert.equal(afterDeleteHref("library"), "/colecoes/colecoes");
  assert.equal(afterDeleteHref("pokedex"), "/pokedex/minha-colecao");
});

// --- Estrutura (sem renderizar): posição, papel, RPC e sessão ---
const manage = readFileSync(new URL("../../components/colecoes/colecoes/collection-manage.tsx", import.meta.url), "utf8");
const lifecycle = readFileSync(new URL("../../components/colecoes/colecoes/collection-lifecycle.tsx", import.meta.url), "utf8");
const actions = readFileSync(new URL("../../app/colecoes/colecoes/actions.ts", import.meta.url), "utf8");

test("'Excluir coleção' fica imediatamente abaixo de 'Arquivar coleção' nos Ajustes", () => {
  const archive = manage.indexOf("<ArchiveCollectionSection");
  const del = manage.indexOf("<DeleteCollectionSection");
  assert.ok(archive > 0 && del > archive);
  const between = manage.slice(manage.indexOf("/>", archive) + 2, del);
  assert.equal(between.trim(), "");
});

test("a exclusão usa a 5039 com a sessão do usuário (sem service role) e confirma o resultado", () => {
  const fn = actions.slice(actions.indexOf("export async function deleteCollection"));
  assert.match(fn, /supabase\.rpc\("delete_collection", \{ p_collection_id: input\.collectionId \}\)/);
  assert.match(fn, /deleteConfirmed\(data, input\.collectionId\)/);
  assert.match(fn.slice(0, 900), /const supabase = await createClient\(\);/);
  assert.match(actions, /import \{ createClient \} from "@\/lib\/supabase\/server";/);
  assert.doesNotMatch(fn.slice(0, 1400), /service|admin/i);
});

test("o botão de confirmar só envia uma vez (guarda de ocupado/concluído) e trava o painel até navegar", () => {
  assert.match(lifecycle, /if \(busy \|\| done \|\| !eligible\) return;/);
  assert.match(lifecycle, /onBusyChange\(busy \|\| done\)/);
  assert.match(manage, /lifecycleBusy \|\| deleteBusy/);
});
