# Abertura da regularização assistida — 5416

**Estado: IMPLANTADA NO LIVE (2026-12-07) — regularização assistida ABERTA.** Execução `run-20261207T201048Z`, manifesto `OPEN_MANIFEST.txt` `86640c4ff726febb3b2de9a8b16c35d46d3522956753511ba847c5528eb51d8f`: PRE PASS → 5416 exit 0 → POST PASS. Cópia canônica `database/schema/5416_open_guardian_regularization.sql` idêntica ao executado. Interface administrativa validada em produção. **Nenhum vínculo registrado**: as três contas existentes de menores seguem pendentes de confirmação do responsável pelo procedimento. Cadastro público de menores continua fechado.

## Decisão do proprietário (2026-12-07)

Dispensado o parecer jurídico formal prévio. A regularização das contas existentes de menores segue um procedimento operacional documentado: **informação clara** ao responsável (termo 2026-12), **confirmação expressa** por escrito do e-mail do próprio responsável, **verificação razoável** da condição de responsável por um segundo canal (sem guardar documentos) e **registro rastreável** (vínculo com versão do termo, data, referência e autor). Nada aqui afirma revisão jurídica externa ou conformidade certificada.

## O que muda

- Só `platform_guardian_regularization_open()` passa a devolver `true`. Tabela, funções do suporte, revogação, restrições da 5414 e convites indisponíveis para menores de 12 (5415): inalterados. Cadastro de novos usuários: inalterado.
- Web (mesmo cartão em Usuários): registrar faixa e vínculo só depois de o suporte marcar os três requisitos do procedimento; textos sem "revisão jurídica".

## Arquivos e hashes (sha256)

| Arquivo | sha256 |
|---|---|
| `5416_open_guardian_regularization.sql` | `5c01b5a113fc2f6ff13db1a53afd89731a3cff79d0bbbaa29b01be45c62e5625` |
| `OPEN_PRE_readonly.sql` | `c9af7d6fe9c5c4fefc0573499c23d8a377a9904f250680f2b7bac30bb30e88b0` |
| `OPEN_POST_readonly.sql` | `69ca15df118ddf2f45408ce227177069bb0424ccc673dd437eecc063e80e2f2f` |
| `OPEN_MANIFEST.txt` | `86640c4ff726febb3b2de9a8b16c35d46d3522956753511ba847c5528eb51d8f` |
| `ROLLBACK_5416.sql` | `73ea1caa246c06a978a6d0d44ba31b3bc13fc6813b6eea712ef714d8354ecc64` |
| `build_5416.py` | `ac435ca241ef6563e7832cfc1d7a6450b533a49db0b5e46f6242dc7c0681364f` |
| `static_check_5416.py` | `9d3f0752f10d3519cb3a046ee89dfd23839d15d603b480893de0b00318f8cac1` |

## Gates

- **PRE:** 5415 presente; regularização fechada e corpo da 5415; nenhum vínculo.
- **POST:** regularização aberta e corpo da 5416; nenhum vínculo; cadastro de menores continua fechado.
- **Comparados PRE × POST (`*_md5`):** funções do cadastro, todas as restrições/funções de convite e do suporte, vínculos e perfis etários — nada além da abertura pode mudar.
- **Rollback:** fecha de novo; vínculos registrados continuam válidos e revogáveis.

`static_check_5416.py`: 9 verificações e 5 mutações detectadas, 0 falhas.
