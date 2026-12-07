# P1 — Exclusão administrativa mínima de conta — 5417

**Estado: IMPLANTADA NO LIVE (2026-12-07) — primeira exclusão real PENDENTE de validação operacional.** Execução `run-20261207T200522Z` (executor STD-005), manifesto `P1_MANIFEST.txt` `e3bdaece1b83660d49aa49fe6d97b30acc2e179544acd88c2886e22ba847efee`: PRE PASS → 5417 exit 0 → POST PASS. Cópia canônica `database/schema/5417_account_deletion_procedure.sql` com bytes idênticos ao executado (`69eb2e06…4e3a`). Nenhum pedido aberto; nenhuma conta alterada. Decisão do proprietário: a primeira exclusão real não é pré-requisito da 5416.

## Diagnóstico (leitura somente do catálogo no LIVE, 2026-12-07)

- Seis ligações **RESTRICT** impedem excluir o usuário em Authentication: `inventory`, `collection`, `bulk_operation`, `collection_creation_request`, `storage_container_creation_request` (dono) e `collection_master_set_finish.adopted_by_user_id`.
- Abaixo delas, a árvore de coleção e fichário tem RESTRICTs internos (alocação → exemplar, fichário → página → região/posição → imagens, local) que determinam a ordem de remoção.
- Os gatilhos de guarda ligados a DELETE já liberam a exclusão em cascata ou depois de os exemplares saírem: atividade imutável ("dono não existe"), Lock de posição ("exemplar não existe"), presença de escopo e referência ("coleção não existe").
- O restante (perfil, lista de desejos, favoritos, localização, Rede, idade, aceites, atividades, participações) é CASCADE/SET NULL e sai com o usuário.
- **Storage:** `avatars`, `binder-slot-image` e `collection-cover`, com pasta = id do titular. A exclusão direta pelo SQL é bloqueada (`protect_delete`), então a remoção é pelo painel.
- **Evidência do responsável (5415):** antes, era apagada em cascata com a conta. Agora é conservada com referência nula e pseudônimo.
- **F1-A1:** as tabelas internas de histórico do inventário saem em cascata com o inventário do titular (consequência da exclusão; nenhuma alteração na F1).

## O que entra

- `platform_guardian_consent`: a referência ao menor passa a ser anulável (SET NULL), com `minor_user_ref` (pseudônimo sha256 — **não é anonimização**), `account_closed_at` e `retain_until` (+12 meses).
- `account_deletion_request`: pedido, pseudônimo, referência, data, operador, contagens e estado `SUSPENDED → PURGED → COMPLETED` (ou `CANCELLED`). O id do usuário só fica enquanto o pedido está aberto. RLS sem políticas.
- **Funções do operador**, sem `security definer` e sem nenhum privilégio para anon, authenticated ou service_role (só o papel `postgres`, pelo executor):
  - `p1_suspend_account`: bloqueia novos logins e renovações; **não invalida tokens já emitidos** — registra a janela de espera (≥ validade do token de acesso do projeto, mínimo 60 min) e o expurgo só é aceito depois dela;
  - `p1_cancel_account_deletion`;
  - `p1_purge_account_data`: ordem segura, transação única, janela registrada; dados de outra conta preservados (acabamento alheio reatribuído ao dono da coleção; vínculos cruzados desfeitos sem apagar exemplares, coleções ou fichários do outro titular); só a inconsistência "local do titular usado por outra conta" recusa;
  - `p1_complete_account_deletion`: exige Authentication e Storage vazios e sem resíduos;
  - `p1_purge_expired_evidence`.
- `build_p1.py bind`: gera os arquivos de cada fase em `database/operations/account-deletion/bound/` (fora do git).

Procedimento completo: `docs/operations/account-deletion-runbook.md`.

## Arquivos e hashes (sha256)

| Arquivo | sha256 |
|---|---|
| `5417_account_deletion_procedure.sql` | `69eb2e06be7a6af25b3de2eb3c6defd400cb0e1187f845bc0977e07932024e3a` |
| `P1_PRE_readonly.sql` | `fc1eb3c5984c0abff7a4df94463b39e99e7dcf7fdaea17d4eedaade9604235ed` |
| `P1_POST_readonly.sql` | `0323912d03e44ab08d984e9d56966ed4c20595f7c0a5d2245f6ad9542a6640f2` |
| `P1_MANIFEST.txt` | `e3bdaece1b83660d49aa49fe6d97b30acc2e179544acd88c2886e22ba847efee` |
| `ROLLBACK_5417.sql` | `a7287a600dbb81427850511d9cf2510b8369ec4757eb665b5af5cfe395f3c801` |
| `build_p1.py` | `a440cfbdf283726f278682add3351220dfa659d0b0b0dcf1d42c0c97bc6c8ed3` |
| `static_check_p1.py` | `d9e5cf8ad59f10c4b1406cb85fb78cc0e2f0e34fccd5d10a9ae76f8eb74cd750` |

## Verificação

- `static_check_p1.py`: 24 verificações e 10 mutações detectadas, 0 falhas. Cobre a ordem segura, a janela registrada, a preservação dos dados de outra conta, a ausência de exclusão direta de dados pessoais, a evidência em SET NULL, o acesso só do operador e gates somente leitura nas três fases.
- **Sem compilação PostgreSQL e sem execução:** a primeira validação real da ordem é a primeira exclusão.
- **Homologação:** sem conta de teste nem exclusão real nesta etapa; a primeira exclusão real é homologada com o procedimento (ver runbook).
