// CI-03c-1 — regras puras do bloqueio.
// Executar: node --experimental-strip-types --test lib/conexao/blocking-core.test.ts (a partir de web/)
//
// As respostas abaixo são FIXTURES de teste (formato da 5426), existem só aqui e nunca chegam à aplicação.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  blockConfirmCopy,
  blockResultCopy,
  blockedNickname,
  isBlockContext,
  parseBlock,
  parseBlockedList,
  parseUnblock,
  unblockConfirmCopy,
} from "./blocking-core.ts";

const ID = "33333333-3333-4333-8333-333333333333";

test("bloquear: resposta estrita; só BLOCKED traz o id opaco do próprio bloqueio", () => {
  assert.deepEqual(parseBlock({ status: "BLOCKED", block_id: ID, blocked_at: "2026-12-12T10:00:00Z" }), { status: "BLOCKED", blockId: ID });
  assert.deepEqual(parseBlock({ status: "BLOCKED" }), { status: "UNEXPECTED", blockId: null });
  for (const s of ["NOT_FOUND", "LIMIT", "STALE_KEY", "NOT_PARTICIPANT"]) assert.equal(parseBlock({ status: s }).status, s);
  assert.equal(parseBlock({ status: "SUSPENDED" }).status, "UNEXPECTED");
  assert.equal(parseBlock(null).status, "UNEXPECTED");
  assert.ok(isBlockContext("CONNECTION") && isBlockContext("REQUEST") && isBlockContext("OPPORTUNITY"));
  assert.ok(!isBlockContext("USER") && !isBlockContext(null));
});

test("desbloquear e listar: só chaves aprovadas; nenhum id de usuário aceito", () => {
  assert.equal(parseUnblock({ status: "UNBLOCKED" }), "UNBLOCKED");
  assert.equal(parseUnblock({ status: "NOT_FOUND" }), "NOT_FOUND");
  assert.equal(parseUnblock({ status: "OK" }), "UNEXPECTED");
  const ok = parseBlockedList({ status: "OK", has_more: false, blocked: [{ block_id: ID, nickname: "Ana", blocked_at: "2026-12-12T10:00:00Z" }] });
  assert.equal(ok.kind, "list");
  if (ok.kind === "list") assert.equal(blockedNickname(ok.blocked[0]!), "Ana");
  assert.equal(blockedNickname({ nickname: null }), "Colecionador indisponível");
  assert.equal(
    parseBlockedList({ status: "OK", has_more: false, blocked: [{ block_id: ID, nickname: "Ana", blocked_at: "2026-12-12T10:00:00Z", blocked_id: ID }] }).kind,
    "issue",
  );
  assert.equal(parseBlockedList({ status: "OK", has_more: false, blocked: [{ block_id: "x", nickname: null, blocked_at: "2026-12-12" }] }).kind, "issue");
});

test("textos: confirmação com os quatro efeitos aprovados; nada culpa ou revela", () => {
  const c = blockConfirmCopy("Ana");
  const all = [c.title, ...c.body].join(" ");
  assert.match(all, /deixam de se encontrar/);
  assert.match(all, /são encerradas/);
  assert.match(all, /não é avisad/);
  assert.match(all, /não traz de volta/);
  assert.match(unblockConfirmCopy("Ana").body, /não voltam/);
  assert.equal(blockResultCopy({ status: "BLOCKED", blockId: ID }).title, "Colecionador bloqueado");
});

test("interface: nenhum componente do bloqueio usa id de usuário nem mostra estado ao bloqueado", () => {
  const files = [
    "components/conexao/block-collector-action.tsx",
    "components/configuracoes/blocked-collectors-section.tsx",
    "app/conexao-inteligente/bloqueios/actions.ts",
  ].map((f) => readFileSync(new URL(`../../${f}`, import.meta.url), "utf-8"));
  for (const src of files) {
    assert.ok(!/blocked_id|blocker_id|user_id|userId/.test(src));
    assert.ok(!/você foi bloqueado/i.test(src));
  }
});
