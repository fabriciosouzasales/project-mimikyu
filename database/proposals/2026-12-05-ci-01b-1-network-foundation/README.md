# CI-01B-1 — Fundação da Rede de Conexão Inteligente — rodada A

**Estado: IMPLANTADO E VALIDADO NO LIVE — CI-01B-1 CONCLUÍDO (2026-12-05, Gates 1 e 2 PASS, §7–§9).** Histórico da rodada A: *PROPOSTA v1.1* (CI-01B-1-PREDEPLOY-CORRECTION-01: termo reservado só como apelido inteiro ou palavra; apelido reservado só por participação ativa ou pausada). A implantação depende de autorização específica (STD-005: executor por arquivo, PRE → 5409 → POST). Depende da 5408 (CI-01A). Contrato: `docs/domain-modeling/connections/ci-01-collector-profile-contract.md` §15.

## 1. O que a 5409 cria

| Objeto | Tipo | Acesso |
|---|---|---|
| `network_consent_document` | versões dos textos por finalidade (DRAFT/PUBLISHED/RETIRED, no máximo uma publicada por finalidade) | sem acesso direto; **nenhum texto semeado** (D-13) |
| `network_participation` | uma linha por titular: estado persistido, apelido + chave, alcance, datas | sem acesso direto |
| `network_consent` | autorização vigente por finalidade e versão | sem acesso direto |
| `network_consent_event` | histórico append-only (GRANTED/REVOKED, motivo USER/LEAVE) | sem acesso direto |
| 8 funções do titular | `get_my_network_status`, `save_my_network_profile`, `grant_/revoke_my_network_consent`, `activate_/pause_/resume_/leave_my_network_participation` | `authenticated`; SECURITY DEFINER; `search_path = ''`; só `auth.uid()` |
| 10 funções internas | regras puras, `network_status_for`, `network_apply`, `network_discovery_open()` (= false) | sem EXECUTE para `anon` e `authenticated` |

Todas as tabelas: RLS ligada, nenhuma política, nenhum privilégio para `anon`/`authenticated`. A conta excluída apaga participação, autorizações e histórico (FK em cascata). Localização (5408), perfil, cartas, coleções, inventário e Lista de desejos não são tocados.

## 2. Limite de ativação

Nenhuma função lê dados de outro titular. `network_discovery_open()` devolve `false` e aparece no estado (`discovery_open`); só uma migration revisada, depois de CI-02, CI-03 e CI-04 homologados, pode mudá-la. Sem nenhum texto publicado, a ativação é impossível (requisitos `*_UNAVAILABLE`) — publicar termos, política e declaração de maioridade é um passo próprio, com texto aprovado pelo proprietário.

## 3. Implantação controlada

| Etapa | Manifesto | Passos | PASS | STOP |
|---|---|---|---|---|
| 1 | `CI01B1_MANIFEST.txt` (sha256 `95c3fd3df8e81b9fb4d6c2e1c71045952c2a20f75d99d57beea9d2255f32a254`) | PRE → 5409 → POST | todos os booleanos true | gate reprovado, erro em qualquer passo |
| 2 | `CI01B1_VALIDATION_MANIFEST.txt` (sha256 `d3d0041956784180a4d9d6e22064f3469001007aafae677dbbbfd459f22fd34e`) | POST → 5903 | erro SQLSTATE `C1BOK` "5903 PASS verificacoes=107" | qualquer outro erro |

**Manifestos v1.0 (`f530e4fa…ae09` e `6f205d2f…013c`) INVALIDADOS** — não executar.

Reversão: `ROLLBACK_5409.sql` (recusa se existir qualquer participação, autorização, histórico ou texto). Nenhuma conta ou dado de teste no LIVE.

## 4. Verificação offline (rodada A)

- `python static_check_ci01b1.py`: **191 verificações + 19 mutações, 0 falhas** — RLS e revogações por tabela e sequência, ausência de política e de grant, oito funções do titular seguras e restritas a `auth.uid()`, dez internas sem EXECUTE para clientes, descoberta fechada, elegibilidade recalculada no servidor, saída revogando autorizações, bairro só com CEP confirmado, apelido único entre não encerrados, uma versão publicada por finalidade, gates com um SELECT, manifestos com hashes, V08/V09/V11/V13. Também reexecuta os vetores do apelido contra uma emulação das regras **extraídas do texto da 5409** e confere que o núcleo TypeScript usa as mesmas constantes.
- `web/lib/network/network-core.test.ts`: **10/10** com os mesmos vetores (`network-vectors.json`, 82 casos) que geram os blocos 1–5 da 5903.
- **Não executado:** nenhuma linha rodou em PostgreSQL (sem banco local, por regra; LIVE não autorizado). A primeira execução real é o Gate 1. Gravação real (apelido duplicado, conflito decidido na ativação, intervalo de troca, ativação com textos publicados, pausa, saída) e concorrência ficam para a homologação autorizada do CI-01B-3.

## 5. Arquivos

Gerados por `python build_ci01b1.py` (determinístico, lê `web/lib/network/network-vectors.json`): `5409_create_network_participation_foundation.sql`, `CI01B1_PRE_readonly.sql`, `CI01B1_POST_readonly.sql`, `5903_validate_ci01b1_network_foundation.sql`, `ROLLBACK_5409.sql`, `CI01B1_MANIFEST.txt`, `CI01B1_VALIDATION_MANIFEST.txt`. Verificação: `static_check_ci01b1.py`.

## 6. Revisão 1.1 (CI-01B-1-PREDEPLOY-CORRECTION-01)

- **C1 — termos reservados:** a regra 1.0 bloqueava qualquer apelido que *contivesse* um termo ("Badminton" ⊃ "admin"). Agora bloqueia só quando o apelido inteiro (pela chave, que já neutraliza separadores e trocas visuais) ou uma de suas palavras é o termo; a marca "mmkyu" continua bloqueada em qualquer posição. Palavras: separadas por espaço, ponto, sublinhado, hífen ou mudança minúscula → maiúscula ("AdminAsh" → Admin, Ash).
- **C2 — reserva do apelido:** o índice único passa de "todo registro não encerrado" para **só ACTIVE/PAUSED**. Rascunho em PREPARING não reserva: abandonar a adesão não bloqueia ninguém. Ao salvar, um apelido já usado por participação ativa ou pausada é recusado na hora (`NICKNAME_TAKEN`, só um teste de existência pela chave, sem devolver dado); a garantia final é o índice, conferido na ativação — se outra pessoa ativou o mesmo apelido antes, a ativação devolve `NICKNAME_TAKEN` e o rascunho continua salvo para trocar o apelido e tentar de novo. Sem rotina de limpeza.
- Nada mais mudou: estados, elegibilidade, autorizações, histórico, funções do titular, privilégios e trava de descoberta.

## 7. Gate 1 — implantação no LIVE (CI-01B-1-GATE1-LIVE-EXECUTION-01)

- **Parecer independente STD-005:** PASS COM RESSALVAS (nenhum P0/P1; oito P2).
- **Execução** `run-20261205T222657Z` (executor v1.4, papel `postgres`, CLI `supabase@3.2.0`), 2026-12-05 22:26:57–22:27:10 UTC, manifesto `CI01B1_MANIFEST.txt` sha256 `95c3fd3df8e81b9fb4d6c2e1c71045952c2a20f75d99d57beea9d2255f32a254`:
  - PRE: exit 0, gate PASS (objetos ausentes, CI-01A presente, Auth, NFC, pode criar);
  - 5409: exit 0;
  - POST: exit 0, gate PASS (12 booleanos true: tabelas com RLS e fechadas, funções do titular seguras, internas sem EXECUTE para clientes, sem participação, sem texto publicado, descoberta fechada, dependentes previstos, localização intacta).
- **Resultado: Gate 1 PASS.** Sem desvio. Logs operacionais fora do repositório.
- **Cópia canônica:** feita no fechamento (§9).
- **Pendências preservadas** (parecer independente): concorrência revogar × ativar (CI-02/03/04 devem filtrar pelo estado **derivado**); duplo clique no primeiro salvamento; testes comportamentais reais (conflito de apelido, ativação com textos publicados, pausa, saída, limite de 30 dias, concorrência) — pendentes de homologação no CI-01B-3, não validados pela 5903; decisão sobre `service_role` nas funções internas.

## 8. Gate 2 — validação 5903 no LIVE (CI-01B-1-GATE2-LIVE-VALIDATION-01)

- **Execução** `run-20261205T223508Z` (executor v1.4, papel `postgres`, CLI `supabase@3.2.0`), 2026-12-05 22:35:08–22:35:21 UTC, manifesto `CI01B1_VALIDATION_MANIFEST.txt` sha256 `d3d0041956784180a4d9d6e22064f3469001007aafae677dbbbfd459f22fd34e`:
  - POST: exit 0, gate PASS (12 booleanos true);
  - 5903 (`959e7339…`): exit 1 com `ERROR: C1BOK: 5903 PASS verificacoes=107` — sentinela esperada; a transação somente leitura foi desfeita pela própria exceção; nenhum rollback complementar necessário. O "STOP: erro no passo 2" do executor é o comportamento previsto para validações que terminam em sentinela (mesmo padrão da 5902).
- **Resultado: Gate 2 PASS.** Provado no banco: regras puras com os 82 vetores (apelido, requisitos, estado derivado, alcance, transições), 28000 sem identidade nas oito funções, titular fictício como `NOT_PARTICIPANT` com descoberta fechada, 13 erros de entrada/estado com o código certo antes de qualquer escrita, saída/revogação sem registro sem efeito, entrada válida chegando à gravação (25006) e privilégios.
- **Não provado (pendente de homologação no CI-01B-3):** gravação real — conflito de apelido e decisão na ativação, limite de 30 dias, ativação com textos publicados, pausa, saída com revogação e histórico — e concorrência.

## 9. Fechamento (CI-01B-1-CLOSEOUT-AND-PUBLISH-01)

- Cópia canônica: `database/schema/5409_create_network_participation_foundation.sql`, sha256 `1c06999729bde84ad7932590c6f36e395e48b44709daa6dc1c1519c3d9f4f555`, idêntica byte a byte à executada no Gate 1.
- A 5903 permanece só neste pacote (validação, não estrutura). Manifestos e evidências preservados; logs operacionais fora do repositório.
- Estado: fundação instalada; participação ainda indisponível ao colecionador; descoberta bloqueada; CI-01B-2 e CI-01B-3 pendentes; CI-01B completo não homologado. Pendências no contrato CI-01 §15.5.
