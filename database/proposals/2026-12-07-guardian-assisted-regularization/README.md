# Regularização assistida de contas existentes de menores — 5415

**Estado: IMPLANTADA NO LIVE (2026-12-07), regularização FECHADA.** Execução pelo executor STD-005 com o manifesto `GUARD_MANIFEST.txt` `2822d83778228d94994e92155da9d98e97564ca0cacc7ec75f01a5b9b20a548f`: PRE PASS → 5415 → POST PASS (informado pelo proprietário; identificador do run não registrado nesta documentação). Cópia canônica `database/schema/5415_guardian_assisted_regularization.sql` com bytes idênticos ao arquivo do manifesto (`3accf3d2…cba5c`). Cartão administrativo validado em produção pelo proprietário. Nenhum vínculo registrado. Abertura: pacote 5416 (`2026-12-07-guardian-regularization-open`).

## Decisões do proprietário (2026-12-07)

Preservar e regularizar as contas existentes de 4, 9 e 13 anos, condicionado à validação jurídica; cadastro novo de menores de 17 continua fechado; convites de colaboração indisponíveis para menores de 12; colecionismo privado preservado; Rede 18+, CEP e coleção pública como na 5414; sem módulo familiar, painel de responsáveis ou automações de supervisão.

## O que entra

- `platform_guardian_consent`: um vínculo ativo por conta, histórico preservado (revogar não apaga). Só: nome, e-mail, relação (mãe/pai/responsável legal), escopo (`CHILD_CONSENT` para menor de 12 — LGPD art. 14 §1; `TEEN_LINK` para 12–16 — Lei 15.211/2025 art. 24), versão do termo, data da confirmação escrita, referência do pedido, quem registrou/revogou. Nenhum documento. RLS sem políticas, sem acesso pela API.
- Funções do suporte (só administradores, `security definer`): `admin_get_user_guardian_status(username)`, `admin_record_guardian_consent(...)` (recusa com a regularização fechada; exige faixa registrada `UNDER_12`/`TEEN_12_16`; escopo pela faixa) e `admin_revoke_guardian_consent(user, motivo)` (sempre disponível). A faixa confirmada pelo responsável é registrada pela função já existente `admin_correct_user_birth_month` (5413).
- `platform_status_for` (5413): vínculo ativo dispensa `GUARDIAN_REQUIRED`/`UNDER_MINIMUM_AGE` e libera o colecionismo privado; Rede, CEP e coleção pública continuam só para adultos; novas chaves `invites` e `guardian_linked`.
- `invite_collection_member` (corpo protegido executado, `5a5ea206…`) e `respond_collection_invite` (5304, `08f28dcd…`): menor de 12 não convida nem aceita convite; convidado menor de 12 é tratado como inexistente (sem revelar idade). Recusar convite continua livre.
- Inalterados: cadastro de novos usuários (5413), 5414, demais funções.

## Web

Cartão "Regularização assistida de menores" em Usuários (admin): consultar conta → registrar faixa → registrar vínculo → revogar. Botões de registro desabilitados com a regularização fechada. Mensagem para `INVITES_UNAVAILABLE` no compartilhamento. Minuta do termo: `docs/domain-modeling/connections/legal/termo-responsavel-2026-12.md`.

## Arquivos e hashes (sha256)

| Arquivo | sha256 |
|---|---|
| `5415_guardian_assisted_regularization.sql` | `3accf3d28563faedb6ad2439bc169d7e222fbaae0273a891dcf1324bc85cba5c` |
| `GUARD_PRE_readonly.sql` | `f3317fc1466fc6aa35a134101fe24bfb484e8e0098791c7c62d4bef37bd7eaa0` |
| `GUARD_POST_readonly.sql` | `f79f6b94279aacdb452c960102a1ea05dc281f24ffcf28c65c813ee733284f8c` |
| `GUARD_MANIFEST.txt` | `2822d83778228d94994e92155da9d98e97564ca0cacc7ec75f01a5b9b20a548f` |
| `ROLLBACK_5415.sql` | `0fc99b745004c9aacb953ebf8e262383de46c9c1e7178b7cbbd5a7f3828a84d2` |
| `build_5415.py` | `69c865ff7f08e18b84716482b9c11857d911f0e1c5262b2b9b52493acb267c77` |
| `static_check_5415.py` | `89dc496131dd31aeb7726e714ce55ffcd8a787962b8aecea322414bdf68553be` |

## Gates

- **PRE:** fundação 5413 presente; objetos 5415 ausentes; corpos executados das três funções (md5 de `prosrc`); `membros_md5` das participações.
- **POST:** tabela protegida e vazia; regularização fechada; corpos novos; internas sem EXECUTE; funções do suporte seguras e só para `authenticated`; `membros_md5` igual ao PRE (participações intocadas).
- **Rollback:** restaura os três corpos e remove os objetos — só sem vínculos registrados.

## Verificação (offline)

`static_check_5415.py`: 22 verificações e 9 mutações detectadas, 0 falhas. Sem compilação PostgreSQL; a sintaxe só se confirma na execução.

## Ordem

1. Revisão jurídica (itens acima) e aprovação do termo.
2. Publicar a web e executar este manifesto (regularização ainda fechada).
3. Migration própria abrindo a regularização (`platform_guardian_regularization_open() = true`).
4. Por conta: termo enviado → resposta escrita do responsável → suporte registra faixa e vínculo → conferência funcional.
