# Cadastro geral — documentos gerais, perfil etário e restrições no servidor — 5413 + 5414

**Estado: IMPLANTADA NO LIVE — 5413 + 5414 (2026-12-07).** Execução `run-20261207T164922Z` (executor STD-005 v1.4, papel `postgres`), manifesto `PLAT_MANIFEST.txt` `d605d9055eadf0fe3214d63e300d11e0a12e4bc186e8ef9e0f8a26c77d781b15`: PRE PASS → 5413 exit 0 → 5414 exit 0 → POST PASS. Cópias canônicas em `database/schema/` com bytes idênticos aos executados: `5413_create_platform_legal_age_foundation.sql` (`e4816dd4…2cd2b`) e `5414_enforce_platform_age_restrictions.sql` (`107335d6…ea78f`). Web publicada antes (`1762521`, deploy Ready, quatro verificações PASS). Validação funcional do proprietário em produção: login, regularização etária ("Antes de continuar"), Coleções, Pokédex, Meu perfil e Configurações — PASS. Contrato: CI-01 §18.

## 5413 — fundação

- **Documentos gerais** (`platform_legal_document`, `platform_legal_acceptance`, `platform_legal_event`): Termos Gerais de Uso (aceite) e Política de privacidade (ciência), versionados, uma versão publicada por finalidade, histórico append-only. **Nenhum texto é publicado**: sem versão publicada nada é exigido nem registrável.
- **Perfil etário** (`user_age_profile`, `user_age_event`): só mês e ano. Aniversário contado no último dia do mês → a faixa muda no 1º dia do mês seguinte, nunca antes. Faixas `UNDER_12 | TEEN_12_16 | MINOR_17 | ADULT | UNKNOWN`. Declaração do titular uma única vez; correção comprovada só pelo suporte (`admin_correct_user_birth_month`, `is_admin()`, motivo obrigatório, autor registrado).
- **Cadastro** (`platform_record_signup`, gatilho `on_auth_user_created_platform`, separado de `handle_new_user`, que não muda): exige mês e ano válidos, recusa menores de 12 e — com `platform_minor_signup_open() = false` — 12 a 16 anos (vínculo parental pendente). 17 anos cadastra, com as proteções da faixa. Com documentos publicados, exige o aceite das versões vigentes no próprio cadastro.
- **Estado** (`get_my_platform_status`): faixa, documentos, aceites, pendências e capacidades restritivas por padrão.

## 5414 — proteções pontuais no servidor (gerada por `build_5414.py`)

- `platform_require_adult(uid)` (interna): recusa `AGE_RESTRICTED` (42501) se a faixa não for `ADULT` — inclui faixa desconhecida (a conta declara mês e ano antes). Inserida, como **única linha nova** sobre o corpo canônico, em:
  - `set_my_collector_location` (5408) — gravar localização com CEP;
  - `set_collection_visibility` (5307) — **só** ao tornar `PUBLIC`;
  - `save_my_network_profile` (5412), `grant_my_network_consent` (5409);
  - `network_apply` (5409) — **só** na transição para `ACTIVE` (ativar/retomar).
  Remover localização, tornar `PRIVATE`, pausar e sair da Rede continuam livres para todos. Colecionismo privado (coleções, acervo, Pokédex, Lista de desejos) sem nenhuma restrição por idade.
- **Sem bloqueio global da API** (decisão do proprietário, 2026-12-07): nenhum `pgrst.db_pre_request`; o POST confirma a ausência.
- **Contas adultas:** comportamento idêntico depois de declarar mês e ano.

## Fora

- Vínculo com responsável (convite, confirmação, supervisão) e cadastro de 12 a 16 anos — pendentes de definição e revisão jurídica. Contas existentes que declararem 12 a 16 veem "Falta um responsável" na interface; não há bloqueio global no servidor.
- Dados já existentes de contas que venham a ser classificadas como menores (localização já salva, coleção já pública, rascunho na Rede): não são alterados automaticamente; tratamento por procedimento do suporte.
- Criação ou exclusão automática de contas pendentes: não existe.

## Arquivos e hashes (sha256)

| Arquivo | sha256 |
|---|---|
| `5413_create_platform_legal_age_foundation.sql` | `e4816dd490c3526a7a8fa6ba74ebdb23f30e09234f248c04fa60b2fb1b99cd2b` |
| `5414_enforce_platform_age_restrictions.sql` (gerado) | `107335d63af0d415719abc8e76983e32da330368dcdd7a2ed46cab7cd5de31a1` |
| `PLAT_PRE_readonly.sql` (gerado) | `5b3f3853dd6b45d4647c38172aa27403c48cc0032c31db3e10cb64e1e50d94a4` |
| `PLAT_POST_readonly.sql` (gerado) | `157f548dbd225c971f3d5d23b41f04689b51c1d6df44bc163f7514a00019b8e5` |
| **`PLAT_MANIFEST.txt`** (PRE → 5413 → 5414 → POST) | `d605d9055eadf0fe3214d63e300d11e0a12e4bc186e8ef9e0f8a26c77d781b15` |
| `ROLLBACK_5413_A_gatilho.sql` (interruptor, fora do manifesto, gerado) | `f2f5f496a3dbf6292b97f0da8de7c7d00e13194f57b0d9d5fc602a36d6d6d6dc` |
| `ROLLBACK_5413_B_objetos.sql` (remoção completa, fora do manifesto, gerado) | `83e9fd34098eb1438cc9d6a1d8ff70a068eea92b9c8d3fbf19bcc55045dcf344` |
| `build_5414.py` | `721dd797bbe5e5b665e0f302b6076e62b87d433783b95333f5187718148ea78f` |
| `build_plat.py` | `352707efaa4ba273f918c8d4e9787f496c39cd60206b2c3907c5ceee5127d387` |
| `static_check_plat.py` | `18c9220305be7cc32a710d415c3cd1c0017c1d6f53dd2445e61d609eb073a085` |

## Gates

- **PRE:** objetos ausentes; **as cinco funções a guardar com o corpo canônico atual** (md5 de `prosrc` = 5307/5408/5409/5412 — divergência = STOP); gatilhos de `auth.users` e md5 de `handle_new_user`; contagens.
- **POST:** tudo da 5413 (RLS sem políticas, segurança e permissões, gatilho ativo, mesma `handle_new_user`, cadastro de 12–16 fechado, nenhum documento, vetores etários) + corpos novos das cinco funções, mesma segurança, `platform_require_adult` sem EXECUTE para a API, **ausência** de bloqueio global (`pgrst.db_pre_request`).
- **Rollback A (interruptor):** remove só o gatilho do cadastro; não apaga dados nem altera funções; aplicável a qualquer momento.
- **Rollback B:** restaura os cinco corpos canônicos e remove funções e tabelas; com qualquer registro de idade, aceite ou documento, **para sem apagar nada**.

## Verificação (offline)

`static_check_plat.py`: 55 verificações e 20 mutações detectadas, 0 falhas (inclui: cada função guardada = corpo canônico + exatamente uma guarda; guarda da visibilidade só para `PUBLIC`; da Rede só para `ACTIVE`; sem bloqueio global; cadastro aceita 17 e recusa 12–16). Static checks dos pacotes CI-01B-1 e CI-01B-3a continuam 0 falhas. Sem compilação PostgreSQL (não há banco local); a sintaxe só é confirmada na execução.

## Ordem de publicação (obrigatória)

1. **Publicar antes a web** (formulário com mês/ano, tela "Antes de continuar", mensagens de `AGE_RESTRICTED`). Sem a 5413/5414, nada muda.
2. Executar o manifesto (PRE → 5413 → 5414 → POST).
3. Contas existentes declaram mês e ano no próximo acesso.
4. Se o cadastro falhar: `ROLLBACK_5413_A_gatilho.sql`.
5. Publicação de documentos (futura): primeiro a versão aprovada em `APPROVED_PLATFORM_DOCUMENTS` e a página do texto; depois a migration que marca `PUBLISHED`.
