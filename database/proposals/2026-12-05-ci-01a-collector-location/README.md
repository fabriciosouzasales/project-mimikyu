# CI-01A — Onde você coleciona (localização privada do colecionador) — rodada A

**Estado: IMPLANTADO NO LIVE E HOMOLOGADO (2026-12-05) — CI-01A CONCLUÍDO (`CI-01A-CLOSEOUT-01`).** Gate 1 e Gate 2 PASS (§7); cópias canônicas de 5407 e 5408 em `database/schema/`. Contrato: `docs/domain-modeling/connections/ci-01-collector-profile-contract.md` (v0.6, §12.1). As seções 1–6 descrevem a rodada A; onde dizem "não executado", foram superadas pela §7.

## 1. Objetos

| Objeto | Tipo | Pessoal? | Acesso |
|---|---|---|---|
| `geo_br_federative_unit` (27 UFs) | referência IBGE | não | SELECT para `authenticated` (RLS `using (true)`); anon sem acesso; escrita só por migration |
| `geo_br_municipality` (5.571 registros) | referência IBGE | não | idem; índice `(federative_unit_code, name_search)` para a busca por UF |
| `collector_location` | localização do titular | **sim** | RLS sem política e sem privilégio de tabela para anon/authenticated; só pelas funções abaixo |
| `get_my_collector_location()` | função | — | `authenticated`; SECURITY DEFINER; `search_path = ''`; só a linha de `auth.uid()` |
| `set_my_collector_location(integer, integer, text, text)` | função | — | idem; valida e grava (insert/update idempotente) |
| `clear_my_collector_location()` | função | — | idem; apaga a linha do titular |

Separação (D-01): `user_profile` não muda; a localização tem tabela própria, ligada à conta por FK com cascata (exclusão de conta apaga a localização). Brasil apenas (D-02, `country_code = 'BR'` por CHECK, mantido no dado para expansão). Bairro (D-04) e CEP completo (D-05) obrigatórios. Rua, número, complemento e coordenadas não existem no modelo.

## 2. Referência geográfica

- Fonte: API de Localidades do IBGE (`servicodados.ibge.gov.br/api/v1/localidades/...?view=nivelado`), coletada em 2026-12-05 por região intermediária (o canal de leitura limita o tamanho de cada resposta) e consolidada em `source/ibge_municipios_2026-12-05.csv` (sha256 `85b9ee8d…3d1d`).
- Conferências: 5.571 registros, 27 UFs, nenhum código repetido, todo código com os 2 primeiros dígitos = UF, contagem por UF igual à da API, 232 nomes repetidos entre UFs e nenhum repetido dentro da mesma UF (homônimos tratados pelo código IBGE, nunca pelo nome). Os 5.571 registros incluem o DF e o Distrito Estadual de Fernando de Noronha, que a API lista como município.
- Correção registrada: 8 nomes de região imediata vêm da API com U+00BF no lugar do travessão; gravados com "–".
- `name_search` (sem acento, minúsculo, espaços únicos) é gerado pela mesma regra de `web/lib/location/location-core.ts` — conferido nos 5.571 nomes (0 divergências).
- Integridade no banco: a 5407 recusa a própria transação se a contagem ou o md5 do conteúdo (`92f258467ffc7aacc5225bf0e73b1b82`) divergirem do retrato.
- Atualização futura: nova migration gerada por `build_ci01a.py` a partir de um novo retrato.

## 3. Validação do CEP (limitações)

- **Banco:** formato (8 dígitos, não todos zero) e coerência UF × município (FK composta). O banco **não** confere CEP × município (não há tabela oficial de faixas de CEP disponível neste ambiente; as faixas públicas consultadas divergem entre si).
- **Aplicação:** a ação de salvar consulta o ViaCEP (`viacep.com.br/ws/{cep}/json/`, servidor, tempo-limite 3,5 s). CEP inexistente ou de outro estado/município → bloqueia com mensagem no campo; serviço fora do ar, lento ou resposta estranha → **não bloqueia** (salva e avisa que o CEP não pôde ser conferido agora). Bairro sugerido só preenche campo vazio e é avisado; nada é sobrescrito sem aviso.
- **Conferência no dado (CI-01A-VALIDATION-01, 5408 v1.1):** `postal_code_status` separa CEP com formato válido de CEP geograficamente confirmado. Toda gravação pelo titular grava `UNVERIFIED` (também por chamada direta à função); mudar CEP ou município volta a `UNVERIFIED` e apaga `postal_code_confirmed_at`; `CONFIRMED` exige data (CHECK) e nenhuma função exposta ao titular o grava. A futura reconferência no servidor (job privilegiado, antes do CI-01B) é o único caminho previsto para `CONFIRMED`. Regra para a Conexão Inteligente: equivalência por CEP/bairro só com `CONFIRMED`; município é dado declarado (lista fechada), não confirmado pelo CEP.
- **Limitação remanescente:** quem chamar a função diretamente contorna a conferência da interface, mas o registro fica `UNVERIFIED` — nunca é tratado como confirmado.
- **Dependência externa:** ViaCEP (gratuito, sem chave). Não testado com rede real neste ambiente (o sandbox não alcança o serviço); comportamento coberto por testes com respostas simuladas.

## 4. Implantação controlada

| Etapa | Manifesto | Passos | PASS | STOP |
|---|---|---|---|---|
| 1 | `CI01A_MANIFEST.txt` (sha256 `bec55cc5…0370`) | PRE → 5407 → 5408 → POST | todos os booleanos true | gate reprovado, erro em qualquer passo |
| 2 (opcional) | `CI01A_VALIDATION_MANIFEST.txt` (sha256 `6b27ede8…3c65`) | POST → 5902 | erro SQLSTATE `C1AOK` "5902 PASS verificacoes=16" | qualquer outro erro |
| 3 | — | homologação pela interface com a conta do proprietário (salvar, editar, remover) | critérios §11.1 do contrato | — |

Reversão: `ROLLBACK_5407_5408.sql` (recusa se houver localização cadastrada). Nenhuma conta ou dado de teste no LIVE.

## 5. Verificação offline (rodada A)

- `python static_check_ci01a.py`: **66 verificações + 12 mutações, 0 falhas** (inclui L22–L24: o titular nunca grava `CONFIRMED`, mudança de CEP/município reinicia a conferência, status coerente com a data) (RLS, ausência de política e de privilégio na localização, SECURITY DEFINER + `search_path` vazio, identidade obrigatória, grants/revokes de cada função, Brasil apenas, CEP, FK composta, `user_profile` intocado, gates com um SELECT, sentinela única, hashes dos manifestos).
- **Não executado:** nenhuma linha deste pacote rodou em PostgreSQL (não há banco local neste ambiente e o LIVE não está autorizado). Sintaxe e semântica validadas por inspeção e pelo static check — a primeira execução real é o Gate 1.

## 6. Arquivos

Gerados por `python build_ci01a.py` (determinístico): `5407_create_geo_br_reference.sql`, `5408_create_collector_location.sql`, `CI01A_PRE_readonly.sql`, `CI01A_POST_readonly.sql`, `5902_validate_ci01a_collector_location.sql`, `ROLLBACK_5407_5408.sql`, `CI01A_MANIFEST.txt`, `CI01A_VALIDATION_MANIFEST.txt`. Hashes: ver os manifestos.

## 7. Implantação e homologação (rodadas B e C)

- **Gate 1 — implantação** (`CI01A_MANIFEST.txt`), execução `run-20261205T185410Z`: PRE PASS; 5407 exit=0; 5408 exit=0; POST PASS.
- **Gate 2 — validação 5902** (`CI01A_VALIDATION_MANIFEST.txt`), execução `run-20261205T185734Z`: POST PASS; sentinela `C1AOK: 5902 PASS verificacoes=16`; transação revertida pela exceção intencional; nenhum rollback complementar necessário.
- **Cópias canônicas:** `database/schema/5407_create_geo_br_reference.sql` (sha256 `a6fc399fe01c415e2bb1a9e3bc2abca0aeb06a66bf7ca2186f3cfe46096e79d2`) e `database/schema/5408_create_collector_location.sql` (sha256 `5be6d0062f8620392574f2780c58ab5d6a639b8fe877ab08aa044d47357ffd1e`), bytes idênticos aos passos 2 e 3 do manifesto executado. A 5902 permanece só neste pacote (validação, não estrutura).
- **Homologação:** funcional e visual pelo proprietário, com a conta dele (contrato §12.1). Logs operacionais do executor ficam fora do repositório.
- **Limitações aceitas:** remoção real não executada; edição sem mudança efetiva de valores; sem teste entre duas sessões reais; reconferência privilegiada do CEP pendente (CI-01B); a 5902 cobre os controles testados, não todos os cenários de uso.
