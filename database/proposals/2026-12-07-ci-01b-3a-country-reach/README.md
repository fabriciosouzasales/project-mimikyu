# CI-01B-3a — Alcance "Todo o Brasil" (COUNTRY) — 5412

**Estado: IMPLANTADA NO LIVE — CI-01B-3a CONCLUÍDO (2026-12-07).** Execução `run-20261207T025251Z` (executor STD-005, papel `postgres`), manifesto `CI01B3A_MANIFEST.txt` `a93f4f0a40b465eb6eb0be7c3d73ccd6fb949b9e27fc928ab811a5672202c2df`: PRE PASS → 5412 exit 0 → POST PASS (perfis intactos pela comparação `perfis_md5`). Cópia canônica: `database/schema/5412_add_country_network_reach.sql` (bytes idênticos ao executado, `d9c0e5c6…1b21`). Homologação funcional do proprietário: "Todo o Brasil" salvo e persistente. Contrato: CI-01 §15.1 (D-03, emenda 2026-12-07) e §17.

## O que muda

- `network_participation.reach` passa a aceitar `COUNTRY` (restrição `chk_network_participation_reach` trocada num único `ALTER TABLE`).
- `save_my_network_profile` recriada com o **mesmo corpo da 5409**, mudando só a linha da lista de alcances aceitos (gerada pelo `build_ci01b3a.py` a partir de `database/schema/5409`). `CREATE OR REPLACE` preserva dono, `security definer`, `search_path` e permissões.
- Nada mais: `network_effective_reach` só trata o bairro; descoberta fechada; nenhuma permissão nova; nenhum perfil alterado.

## Arquivos e hashes (sha256)

| Arquivo | sha256 |
|---|---|
| `5412_add_country_network_reach.sql` | `d9c0e5c649845140e58db498811e59ddf874778ebf23c6e0119ba1b6cc961b21` |
| `CI01B3A_PRE_readonly.sql` | `fcf7942c3ed4ec8ba835b412aca5d5bbfb5fb6f7809c460a38f2b7fd48ba33a5` |
| `CI01B3A_POST_readonly.sql` | `6714393100d583aa27a6b93129da8b4a7041956a13e20670f9876526202622f6` |
| **`CI01B3A_MANIFEST.txt`** | `a93f4f0a40b465eb6eb0be7c3d73ccd6fb949b9e27fc928ab811a5672202c2df` |
| `ROLLBACK_5412.sql` (fora do manifesto) | `d2fefe6146331c9a4fd146567b647e6123adeb34a991098fa176e492fb4dc1df` |
| `build_ci01b3a.py` | `0321cf71e0c11db5692a37ef129823568173516e8ba46180c286f989a0948604` |
| `static_check_ci01b3a.py` | `5633b80b22dacec508a649c91d9c163da9982a34d750fcc87a7e55798b9ad0ea` |

## Gates

- **PRE:** corpo atual da função = 5409 (md5 `f59a12b25abac248624e3d646776312b`), restrição sem `COUNTRY`, nenhum perfil `COUNTRY`, descoberta fechada, `security definer` + `search_path` vazio, `authenticated` executa e `anon` não; `perfis_md5` (impressão dos perfis existentes, sem dado pessoal).
- **POST:** corpo = 5412 (md5 `dbe99115cbc49ee1fd35225504e214b7`), restrição com as cinco opções e validada, `network_effective_reach('COUNTRY', …) = 'COUNTRY'`, mesmas segurança e permissões, descoberta fechada; `perfis_md5` igual ao do PRE (o executor compara: perfis intactos).
- **Rollback:** para sem alterar nada se existir perfil `COUNTRY`; senão restaura a restrição e o corpo da 5409.

## Verificação (offline)

`static_check_ci01b3a.py`: 27 verificações e 10 mutações, 0 falhas (inclui diff da função = uma linha, transação, ausência de outros comandos, gates somente leitura pela regra do executor, sem chaves `barreira`, TS igual à lista SQL). Static checks dos pacotes CI-01B-1 e CI-01B-2 continuam 0 falhas (vetores da 5903 executada intactos; `COUNTRY` em `reach_5412`). Sem compilação PostgreSQL.

## Ordem de publicação

1. Executar o manifesto (Gate único). 2. Só depois publicar a web: a opção "Todo o Brasil" já está na interface e, antes da 5412, o servidor a recusaria ("Escolha até onde você quer ser encontrado").
