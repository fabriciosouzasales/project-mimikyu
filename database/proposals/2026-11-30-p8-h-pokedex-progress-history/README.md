# Pokédex P8-H — Histórico do Progresso (pacote 5401 + 5402 + 5899)

| Campo | Valor |
|---|---|
| Situação | **B1, B2 e B3 CONCLUÍDAS**: 5401 e 5402 aplicadas no LIVE e canônicas (§13, §15); 5899 v1.1 **PASS** (§14). **N1 PASS** (§16). **PARCIALMENTE HOMOLOGADA — N2 PENDENTE** (§17); a entrega de desenvolvimento da P8 foi encerrada pelo proprietário sem dispensar o N2 |
| Risco | **ALTO** (escrita persistente nova, rotina `SECURITY DEFINER` com identidade do titular, agendamento `pg_cron`) |
| Contrato | `docs/05d-colecoes-e-usuarios.md` §Pokédex P8 (P8-H D1–D4) · regras do R2-F (`docs/domain-modeling/collections/reports-product-contract.md` §4n, D1–D8 e D12) |
| Padrão | STD-005 (V01, V03–V14; V02 não se aplica: a P8-H não depende da barreira 5389) |
| Data | 2026-11-30 |

## 1. Contrato funcional consolidado

- **D1 — Regras do R2-F, adaptadas à Pokédex.** Captura só daqui para frente; nada antes da ativação; um fechamento por dia civil de `America/Sao_Paulo`; o fechamento de *D* vale só se a leitura começar antes de 03h00 de *D+1*; fotografia só quando algo muda ou quando a cobertura (re)começa; cobertura por coleção, separada das fotografias; lacuna nunca interpolada; causa só quando gravada; arquivada continua acompanhada; leitura só do titular; rotina interna. Semântica de tempo idêntica: **dia de referência** (`reference_day`), **instante efetivo da leitura** (`captured_at`) e **execução** (`run_id` → início/fim em `pokedex_progress_capture_run`).
- **D2 — H2.** Estrutura própria: 4 tabelas, 3 funções e 1 job novos. Nenhuma tabela, função, permissão ou agendamento do R2-F é tocado (conferido por md5 antes e depois). Reutilizados: convenções, padrão de segurança, executor, forma dos gates e procedimento de observação N1/N2.
- **D3 — Fotografia.** Coleção · dia de referência · instante da leitura · execução · situação (`ACTIVE`/`ARCHIVED`) · total de espécies no objetivo · conquistadas · percentual da 5188 · **versão da regra** · vetor de **todas** as gerações catalogadas (código, ordinal, espécies, conquistadas, selecionada). Objetivo = conjunto das gerações com `is_selected`. Totais sempre da **5188** e vetor sempre da **5201**, lidos com a identidade do titular; soma das selecionadas ≠ totais → a coleção falha (`P8H_GENERATION_MISMATCH`), nada é gravado e o dia fica sem cobertura.
- **D4 — Experiência** (interface em rodada própria): bloco "Minha evolução" na P8-A; página `/pokedex/meu-progresso/[id]/evolucao`; item "Evolução da completude" dos Relatórios da coleção Pokédex leva a essa página. Nenhum histórico concorrente.

**Versão da regra.** `rule_fingerprint = md5(md5(prosrc 5188) || ':' || md5(prosrc 5201))`, lida do catálogo no instante da captura. Mudou entre duas fotografias = **mudança de método registrada** (sempre gera nova observação). Limite declarado: qualquer redefinição da 5188 ou da 5201 muda a impressão, inclusive uma sem efeito no cálculo — a tela diz "regra de cálculo atualizada; a diferença pode refletir o método", nunca "ganho" ou "perda".

## 2. Integridade temporal

| Cenário | Regra |
|---|---|
| Início | 1ª fotografia = valor real da 5188/5201 no 1º fechamento; nada antes; curva não parte de zero; vínculos existentes não viram "conquistas datadas" |
| Mudança de objetivo | gerações selecionadas diferentes entre duas fotografias = causa gravada. A tela separa **efeito do objetivo** (espécies/conquistadas das gerações incluídas ou removidas, lidas do vetor) e **"Variação nas gerações mantidas"** (diferença nas gerações selecionadas nas duas) — nunca chamada de "novas conquistas" |
| Catálogo | espécies de uma geração mantida mudaram (vetor) = mudança observada do objetivo, sem atribuir causa |
| Simultâneas | objetivo + regra + vínculos no mesmo intervalo: cada parte só onde o vetor/a impressão comprovam; o restante é "variação observada" |
| Redução | permitida e mostrada como mudança observada ("Conquistadas: 414 → 413"); nunca "perda de cartas" |
| Lacuna | falha, atraso ou pausa → dia sem cobertura; nunca retroativo (nem dentro da lacuna); retomada = nova observação + novo intervalo; diferença através da lacuna = "entre dd/mm e dd/mm" |
| Arquivada | continua; situação na fotografia; trecho arquivado indicado a partir do fechamento em que foi observado |
| Excluída | `ON DELETE CASCADE` em fotografia, vetor e cobertura (nada órfão); execuções não têm id de coleção |
| Atual × histórico | o "agora" vem ao vivo da 5188/5201 (leituras já usadas pela P8-A); a leitura do histórico é `STABLE` e nunca grava |
| Duplicidade | PK (coleção, dia); dia coberto → `skipped`; execuções simultâneas → trava consultiva própria (`SKIPPED_CONCURRENT`) |

## 3. Consumo pela interface (esboço — valida o contrato; nada implementado)

Fontes: **H** = `get_my_pokedex_progress_history` (nova) · **A** = leituras atuais da P8-A (5332/5188 e 5201). Unidade: **espécies**. Padrão visual R1–R3 (cabeçalho da Minha Pokédex com divisor dourado; seções `region`; tokens claro/escuro; sem cards de espécie nesta página — não há espécie individual no histórico).

| Componente | Campos | Origem e tempo | Sem histórico | 1 fotografia | Sem mudança | Lacuna | Objetivo mudou | Falha de leitura | Arquivada |
|---|---|---|---|---|---|---|---|---|---|
| P8-A "Minha evolução" | `tracking_since`, `last_covered_day`, 1ª e última fotografia (`conquered`, `total`), agora (A) | H = fechamentos; A = ao vivo | "O acompanhamento começa no fechamento desta noite" + valor atual | "A evolução aparece a partir do próximo fechamento"; sem minigráfico | "Sem mudanças desde dd/mm" | aviso discreto com nº de dias sem registro | variação de conquistadas mostrada separada do objetivo ("objetivo ajustado") | bloco some com aviso curto; P8-A segue | "acompanhamento continua", sem ação |
| Minigráfico | `snapshots[].day/conquered` + `coverage` | fechamentos; "agora" não entra | oculto | oculto | linha plana | trecho interrompido | losango no fechamento | — | faixa do trecho |
| Página — cabeçalho | `tracking_since`, `last_covered_day`, `captured_at` do último | "Acompanhando desde dd/mm/aaaa · último fechamento dd/mm (lido às hh:mm)" | só o "começa esta noite" | igual | igual | igual | igual | erro com "Tentar novamente" | rótulo "Coleção arquivada" |
| Indicadores (3) | agora (A) × 1ª fotografia (H) | conquistadas agora; variação desde o início (± espécies, ± p.p. por `progress`); objetivo (atual e variação) | só "agora" | variação contra o agora | 0 | variação vale entre fechamentos comprovados | objetivo com variação própria | — | igual |
| Gráfico de evolução | `snapshots[]`, `coverage[]`, agora | degraus das conquistadas; teto tracejado = `total`; ponto "agora" separado | oculto | um ponto + agora | plano | interrompido | losango (+ teto muda) | — | faixa |
| Por geração | `snapshots[].generations[]` (1ª × última, ou entre fotografias) | tabela: geração, conquistadas antes → depois, espécies, seleção | oculto | oculto | "sem mudança" | período "entre dd/mm e dd/mm" | linhas "incluída"/"removida"; mantidas com "Variação nas gerações mantidas" | — | igual |
| Mudanças registradas | todas as fotografias + lacunas | lista decrescente: fechamento, conquistadas, objetivo, %, causa gravada (objetivo, situação, regra) | vazio explicado | "Início do acompanhamento" | só o início | linha "sem registro de dd/mm a dd/mm" | causa "Objetivo: −Geração IX" | — | causa "Arquivada" |
| Último fechamento × agora | última fotografia + A | "Desde o último fechamento: +2 espécies (ainda não registradas)" | — | igual | "nada mudou desde" | igual | igual | só H | igual |

Responsivo: desktop com indicadores e gráfico lado a lado; tablet empilha os indicadores acima do gráfico; celular empilha tudo e "Mudanças registradas" vira cartões. Claro e escuro pelos tokens do módulo; gráfico legível sem cor (formas e traço). Nenhuma decisão de produto ausente foi encontrada: o vetor completo (D3) e a impressão da regra cobrem objetivo, catálogo e método.

## 4. Arquivos

| Arquivo | Papel |
|---|---|
| `src/*` | modelos (com marcadores `__MD5_*__`); **nunca** executados |
| `build_p8h.py` | gera os executáveis e os manifestos; exige que os canônicos do repositório (5188, 5201, 5358, 5359) batam com o retrato do LIVE |
| `5401_create_pokedex_progress_history.sql` | fundação: tabelas, rotina por coleção, rotina diária, leitura do titular; precheck e postcheck internos; uma transação |
| `5402_schedule_pokedex_progress_capture.sql` | agendamento `pokedex-progress-daily-capture` às 03h10 UTC (00h10 de Brasília) |
| `5899_validate_pokedex_progress_history.sql` | validação funcional e de segurança, transação sempre desfeita (sentinela `P8HOK`) |
| `P8H_PRE_readonly.sql` · `P8H_POST_readonly.sql` · `P8H_POST_SCHEDULE_readonly.sql` | gates do executor |
| `P8H_N1_readonly.sql` · `P8H_N2_readonly.sql` | observação dos dois primeiros fechamentos reais (e verificação periódica) |
| `ROLLBACK_5402.sql` | **pausa**: remove só o job; histórico preservado |
| `ROLLBACK_5401.sql` | remove a fundação **só sem histórico** e sem job; com histórico recusa |
| `P8H_MANIFEST.txt` · `P8H_VALIDATION_MANIFEST.txt` · `P8H_SCHEDULE_MANIFEST.txt` · `P8H_N1_MANIFEST.txt` · `P8H_N2_MANIFEST.txt` | manifestos (`passo|arquivo|sha256|modo`) |
| `static_check_p8h.py` | verificação estática com mutações |

Constantes (gerador): 5188 `27ccf512…6a1` · 5201 `64ba3769…d9c` · R2-F rotina `827139f6…0e2b8` · R2-F leitura `1cfb2bff…20062` · job R2-F `6b82e8d0…f865c` · **novas**: rotina por coleção `d48b7caba9c674c48fcf5de2790449a4` · rotina diária `8e58debd709352e6c662605094c44864` · leitura `a3bb4e5c72519a4116a5e9eb4484be46` · comando do job `1d7158ab6e9f5265f267a72c74b8371e`. Hashes dos arquivos: saída de `python build_p8h.py` e manifestos.

## 5. Ordem de execução (rodada B, cada passo com autorização própria)

1. `-Simular` do executor com `P8H_MANIFEST.txt` (sem conectar).
2. `P8H_MANIFEST.txt`: PRE (gate) → **5401** → POST (gate).
3. `P8H_VALIDATION_MANIFEST.txt`: POST → **5899** entre 03h15 e 23h50 de Brasília. PASS = erro exato `P8HOK: 5899 PASS …` (o executor para com exit ≠ 0 de propósito; mesma leitura da 5898).
4. Com 5899 PASS: cópia canônica de 5401 em `database/schema/`.
5. `P8H_SCHEDULE_MANIFEST.txt`: POST → **5402** → POST do agendamento. Cópia canônica da 5402.
6. Manhã seguinte: `P8H_N1_MANIFEST.txt`. Manhã do 2º dia: `P8H_N2_MANIFEST.txt`. A operação noturna só é dada como homologada com N1 e N2 PASS.

STOP em qualquer divergência material. Nada é ajustado no LIVE para passar.

## 6. Segurança

- Tabelas em `public` com RLS ligada, **sem política**, e `REVOKE ALL` de `PUBLIC`, `anon`, `authenticated` e `service_role` (o padrão do `postgres` em `public` concede `service_role` — revogado).
- Rotinas em `internal` (sem `USAGE` para clientes), `SECURITY DEFINER`, `search_path = ''`, `EXECUTE` revogado de todos os papéis cliente. Só o dono (`postgres`, via `pg_cron`) executa.
- Leitura: `auth.uid()` obrigatório (28000); argumento nulo (22023); só coleção Pokédex **do próprio titular** — coleção alheia, compartilhada com você (membro), de Set ou inexistente → `P0002` com a mesma mensagem; `EXECUTE` só `authenticated`.
- Identidade na captura: definida **só** na rotina por coleção, depois das recusas, nas duas configurações lidas por `auth.uid()`, conferida antes da 5188 e limpa logo depois da 5201, antes de qualquer escrita. A rotina diária chama cada coleção dentro de um bloco com `EXCEPTION`: falha desfaz identidade, cobertura e fotografia daquela coleção; as outras seguem.
- Registro de execução guarda só `SQLSTATE` e código `P8H_*` — nunca mensagem livre ou dado de usuário.
- Concorrência: trava consultiva própria (`mmkyu.p8h.pokedex_progress_capture`), distinta da do R2-F; PK impede dois fechamentos do mesmo dia.
- Nenhum gatilho (nem nas tabelas novas, nem nas operações de vínculo). R2-F, 5188, 5201: md5 conferidos em precheck, postcheck, PRE, POST e harness.

## 7. Verificações desta rodada

| Verificação | Resultado | Classe |
|---|---|---|
| `python static_check_p8h.py` | **52 verificações PASS, 36 mutações PASS, 0 falha** (após B1/B2) | validado automaticamente (estático) |
| Gerador determinístico (duas execuções, sha256 iguais) | PASS | validado automaticamente |
| Canônicos do repositório = retrato do LIVE (5188, 5201, 5358 ×2, 5359) | PASS | validado automaticamente |
| PRE pelo conector, somente leitura (evidência; não substitui o gate do executor) | PASS: `postgres`, objetos e job ausentes, dependências e R2-F canônicos, `auth.uid()` lê as duas configurações, `internal` sem uso de cliente, `pg_cron`, fuso, 1 coleção Pokédex, `dependencias_md5 = 82ed5198…` | validado no banco (leitura) |
| Compilação PL/pgSQL das rotinas (bloco `DO` em transação somente leitura, corpo idêntico, saída antes de executar) + mutação provando que SQL embutido inválido é recusado | PASS (`COMPILE_OK`; mutação recusada com 42601) | validado no banco (leitura) |
| Percurso de leitura da rotina com a coleção real (identidade + 5188 + 5201 + conferências, sem escrita) | PASS: soma das gerações = totais (1.025 / 414), 9 gerações distintas, identidade limpa, ≈ 27 ms | validado no banco (leitura) |
| Compilação do harness 5899 | **não verificada no banco** (texto longo; conferido por inspeção e pelo static check) | pendente (rodada B) |
| Comportamento funcional (cenários 1–15) | **não executado** | pendente: 5899 na rodada B |

## 8. Validação 5899 — cobertura

| Nº | Cenário | Como |
|---|---|---|
| 1 | rotina sem escrita alcança todas as coleções Pokédex, nada grava, identidade limpa | executado na transação |
| 2 | janela: fora de 00h–03h só `OUTSIDE_WINDOW` | executado |
| 3 | 1ª fotografia = valor real (SQL independente + 5188), vetor = 5201, soma = totais, versão da regra | executado |
| 4 | nunca retroativo/futuro; argumentos e alvos inválidos; recusa sem escrita | executado |
| 5–6 | idempotência no mesmo dia; continuidade sem nova fotografia | executado |
| 7 | lacuna, retomada com nova observação; lacuna nunca preenchida | executado |
| 8 | remover e incluir geração (5203 como titular); "Variação nas gerações mantidas" = 0 | executado (escreve e desfaz) |
| 9 | redução por vínculo removido | executado (escreve e desfaz) |
| 10 | histórico × agora; leitura não grava; vetor coerente em todas as fotografias lidas | executado |
| 11 | dia sem mudança não grava; versão da regra diferente gera nova observação | executado |
| 12 | falha real (geração desativada → vetor ≠ 5188): sem escrita, código na rotina, identidade limpa, lacuna e retomada; mecanismo de desfazer a identidade | executado (escreve e desfaz) |
| 13 | coleção arquivada continua e registra a situação | executado (escreve e desfaz) |
| 14 | anon, service_role, sem identidade, outra conta, membro da coleção (se houver), titular de Set, titular | executado |
| 15 | cascata na exclusão (catálogo); dados e objetos do R2-F intactos | executado (catálogo + retrato) |
| — | duas sessões simultâneas; janela 00h–03h real; execução pelo `pg_cron` | **não exercitável numa sessão**: N1/N2 e observação |

Limites declarados: a 5899 trava por segundos a linha da coleção do titular e a da geração desativada no cenário 12 (escrita de outras sessões espera); só há 1 coleção Pokédex no LIVE, então isolamento **entre titulares na captura** é provado pela conferência `auth.uid() = titular` + filtro por dono da 5188/5201, não por duas coleções reais.

## 9. Operação, monitoramento e custo da H2

- **Diário:** job 00h10; janela até 03h00. Custo medido hoje: ≈ 27 ms por coleção (5188 ≈ 8–17 ms + 5201 ≈ 4–7 ms) + escrita só quando muda. Uma coleção hoje; linear no número de coleções Pokédex.
- **Monitoramento:** mesma rotina já usada no R2-F — um SELECT somente leitura pela manhã (`P8H_N2_readonly.sql` serve de verificação periódica) e `cron.job_run_details`. Sem painel novo; as rotinas ficam desacopladas (falha de uma não afeta a outra).
- **Diagnóstico sem dado privado:** execução registra contadores, `SQLSTATE` e código `P8H_*`; nenhuma mensagem livre ou id de usuário.
- **Crescimento:** no máximo 1 fotografia/coleção/dia (só quando muda) + 1 linha de vetor por geração catalogada (hoje 9); cobertura em intervalos; execuções retidas 400 dias. Pior caso: ~365 fotografias e ~3.300 linhas de vetor por coleção por ano.
- **Custo adicional da H2 sobre o R2-F:** 1 job, 4 tabelas, 3 funções, 1 verificação matinal a mais; ≈ 30 ms/noite por coleção Pokédex. Sem infraestrutura nova de monitoramento.
- **Leitura do histórico:** ainda não medida (tabelas inexistentes); a 5899 registra o tempo (`leitura=` na sentinela).

## 10. Riscos residuais

1. **Concorrência real e `pg_cron`** só observáveis em N1/N2 — mitigado pela trava, PK e idempotência.
2. **Impressão da regra sensível a qualquer redefinição** da 5188/5201 — tratada como mudança de método, sem rotular ganho/perda.
3. **Reversão com histórico** exige decisão própria (apagar histórico real é irreversível); a pausa (R5402) é o caminho operacional.
4. **Harness escreve e desfaz em dados reais** dentro da transação (travas de segundos) — sentinela garante que nada persiste.
5. **Compilação do harness** não verificada no banco nesta rodada.
6. Só 1 coleção Pokédex no LIVE: o isolamento multi-titular da captura é provado por construção, não por dados.

## 11. Pendências

- ~~Auditoria independente~~ feita (NO-GO por B1/B2, corrigidos em §12).
- Rodada B autorizada (seção 5). Interface da P8-H em rodada própria, depois de N1/N2.

## 12. Correções da auditoria independente (2026-11-30)

**B1 — identidade incompleta na 5899 (bloqueante para execução).**
- Fato: `auth.uid()` no LIVE = `coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'))::uuid` — `claim.sub` tem **precedência** sobre `claims`.
- Nas verificações 3, 8 (duas vezes) e 10 só `claims` era gravada/limpa. Hoje funcionaria por acaso (a rotina deixa `claim.sub = ''`), mas um `claim.sub` residual venceria e a chamada rodaria com outra identidade — sem nenhuma conferência que denunciasse.
- Varredura de todas as simulações: 3, 8, 10 e 14 (anon, sem identidade, estranho, membro, titular de Set, titular) e o teste de mecanismo 12d.
- Correção (5899 v1.1): toda gravação e toda limpeza passam a tratar **as duas** configurações juntas, e cada simulação é seguida de conferência objetiva — `auth.uid() = esperado` (FAIL 3i, 8e, 8g, 10f, 14o–14r) ou `auth.uid() is null` depois de limpar/sem identidade (FAIL 3j, 8f, 8h, 10g, 14s, 14t). Uma identidade que não vale faz a validação **falhar**, nunca passar por engano. Nenhuma verificação funcional removida ou afrouxada.
- Prevenção: `ID1` (toda gravação de `claims` acompanhada da de `claim.sub`) e `ID2` (toda simulação conferida por `auth.uid()`), com 4 mutações.
- 5401/5402 **inalteradas** (a rotina já grava e limpa as duas; não há defeito nelas).

**B2 — N1/N2 sem prova da execução automática (bloqueante para homologação operacional).**
- Fatos (LIVE, só leitura): `cron.log_run = on`; `cron.job_run_details` guarda `jobid`, `runid`, `job_pid`, `username`, `command`, `status`, `start_time`, `end_time` (histórico desde 2026-08-19). A captura grava `started_at` e `reference_day`, mas **não** o pid nem o `runid` do job.
- Correção (N1/N2 v1.1), só com registros existentes:
  - **job esperado**: nome, ativo, horário, papel e md5 do comando;
  - **sucesso**: execução do job com `status = 'succeeded'`, mesmo papel e comando, iniciada antes de 03h00 do dia D+1;
  - **ligação**: a captura `COMPLETED` do dia D começou **dentro** do intervalo `start_time..end_time` dessa execução, e o dia do job é D+1;
  - **N2**: exatamente uma execução do job por dia; cada captura ligada a exatamente uma execução bem-sucedida e vice-versa; nenhuma execução do job falhada; ≥ 2 fechamentos pelo job;
  - **manual × automática × repetida**: captura sem execução do job sobreposta = **manual** (`sem_captura_fora_do_job` exige zero); mais de uma captura por dia = **tentativa repetida** (`sem_tentativa_repetida`/`um_fechamento_por_dia`); mais de uma execução do job por dia = repetição do agendador (`uma_execucao_job_por_dia`).
  - Verificações anteriores (cobertura, balanço, vetor, janela, R2-F) preservadas (`CR:keep`).
- Prova da lógica no LIVE (só leitura), aplicada às tabelas e ao job do **R2-F**: 22 execuções do job ↔ 22 capturas, cada uma dentro do intervalo do job (52–111 ms após o início), uma execução por dia, nenhuma falha; e a única captura fora do job é exatamente o teste manual A4 do R2-F (`OUTSIDE_WINDOW`) — a classificação "manual" funciona com dado real.
- **Limite declarado:** a ligação é **temporal**, não por chave (sem pid/runid gravado na captura). Uma execução manual iniciada dentro do mesmo intervalo do job seria barrada pela trava (`SKIPPED_CONCURRENT`) e contaria como segunda captura do dia — N1/N2 reprovam. **Menor controle operacional suficiente:** nenhuma execução manual de `internal.capture_pokedex_progress()` entre a 5402 e o N2 (a 5899 roda antes da 5402 e é sempre desfeita). Gravar o `runid` exigiria mudar a 5401 — não proposto, porque o controle temporal + a regra operacional bastam.
- Prevenção: `CR:N1`, `CR:N2`, `CR:link`, `CR:keep`, com 5 mutações.

**Integridade:** regenerados só 5899, N1, N2 e os manifestos que os citam (`P8H_VALIDATION_MANIFEST`, `P8H_N1_MANIFEST`, `P8H_N2_MANIFEST`). 5401, 5402, PRE, POST, POST do agendamento e reversões **byte a byte iguais** (sha256 conferido); `P8H_MANIFEST` e `P8H_SCHEDULE_MANIFEST` inalterados. Canônicos (5188, 5201, 5358, 5359) = retrato do LIVE.

## 13. Rodada B1 — implantação da 5401 (2026-12-01)

| Item | Evidência | Resultado |
|---|---|---|
| Autorização | proprietário, exclusiva para a 5401 | — |
| Execução | executor por arquivo v1.4, papel `postgres`, CLI `supabase@3.2.0`, projeto LIVE `mimikyu-core`; registro `run-20261201T000039Z` (fora do repositório) | — |
| Manifesto | `P8H_MANIFEST.txt`, sha256 `6d76af854d367a6435c9e76d547c8ef8334ea83902c21bdc9a212bd5ad78e9fb` (o auditado) | conferido |
| Passo 1 — PRE (gate) | sha256 `596f7adc…1a11`; todos os booleanos `true`; `colecoes_pokedex = 1`; `dependencias_md5 = 82ed51988aec64f574060070bd301fa4` | **PASS** |
| Passo 2 — 5401 (write) | sha256 `fa6b8674…cafb`; 00:00:44Z → 00:00:49Z; exit 0; precheck e postcheck internos passaram (transação confirmada) | **PASS** |
| Passo 3 — POST (gate) | sha256 `03f736a4…d028`; corpos, `SECURITY DEFINER`/`search_path`, leitura `STABLE`, sem EXECUTE de cliente nas rotinas, leitura só `authenticated`, sem PUBLIC, RLS sem política, sem privilégio de cliente nas tabelas, cascata, tabelas vazias, job ausente, sem gatilho; `dependencias_md5` igual ao do PRE | **PASS** |
| Resultado do executor | "PASS (todos os passos concluídos e gates aprovados)" | **PASS** |

**Conferência independente por leitura (2026-12-01, conector, transação somente leitura):**
- Funções: rotina por coleção `d48b7cab…49a4`, rotina diária `8e58debd…4864`, leitura `a3bb4e5c…e46` = arquivo; todas `SECURITY DEFINER`, `search_path=""`, dono `postgres`; ACL das rotinas internas = só `postgres:EXECUTE`; leitura = `postgres:EXECUTE, authenticated:EXECUTE`, `STABLE`.
- Tabelas (4): RLS ligada, 0 políticas, 0 gatilhos, ACL só `postgres`; linhas 0/0/0/0 (execuções/fotografias/vetor/cobertura) — nenhuma captura antecipada.
- Chaves estrangeiras: fotografia → coleção, cobertura → coleção e vetor → fotografia em cascata; fotografia → execução `SET NULL`.
- Agendamento: nenhum job da P8-H; jobs do LIVE inalterados (5).
- Protegidos: 5188 `27ccf512…`, 5201 `64ba3769…`, rotina R2-F `827139f6…`, leitura R2-F `1cfb2bff…`, job R2-F `6b82e8d0…|5 3 * * *|true`; dados do R2-F 17/9/23 (fotografias/cobertura/execuções), iguais aos de antes; ACL das tabelas do R2-F só `postgres`.

**Cópia canônica:** `database/schema/5401_create_pokedex_progress_history.sql` = arquivo aplicado, diferindo só no bloco Status; md5 dos três corpos conferido igual ao LIVE.

**Não executados nesta rodada:** 5899, 5402, N1/N2, qualquer captura. Próximo passo: 5899 (`P8H_VALIDATION_MANIFEST.txt`, sha256 `b44e6cd1f90fd9e86274ed719d53df0dbc3df27e9f47017ce43abe668f6b7d1b`), entre 03h15 e 23h50 de Brasília, com autorização própria.

## 14. Rodada B2 — validação 5899 (2026-12-01)

| Item | Evidência | Resultado |
|---|---|---|
| Execução | executor v1.4, papel `postgres`, CLI `supabase@3.2.0`, LIVE `mimikyu-core`; registro `run-20261201T001609Z` (fora do repositório); 00:16:09Z–00:16:18Z = 21h16 de 30/11 em Brasília, dentro da janela da 5899 | — |
| Manifesto | `P8H_VALIDATION_MANIFEST.txt`, sha256 `b44e6cd1f90fd9e86274ed719d53df0dbc3df27e9f47017ce43abe668f6b7d1b` (o auditado) | conferido |
| Passo 1 — POST (gate) | sha256 `03f736a4…d028`; os 13 controles `true`; `tabelas_vazias`, `job_ausente`; `dependencias_md5 = 82ed51988aec64f574060070bd301fa4` (igual à B1) | **PASS** |
| Passo 2 — 5899 v1.1 | sha256 `dcc82b49…f924`; exit 1 com **exatamente** `ERROR: P8HOK: 5899 PASS seco=139 fechamento=20.6 leitura=1.7 membro=testado`, contexto "inline_code_block line 3 at RAISE" (o bloco da sentinela, o último do texto) | **PASS** (contrato §5: a sentinela só é alcançada se nenhum dos blocos 0–15 falhar; aborta a transação implícita) |
| Estado do executor | "STOP: erro no passo 2 (exit 1) — conferir se a transação foi desfeita; sem rollback redundante" | esperado (mesma leitura da 5898 da P8-B) |

**O que o PASS prova.** O texto compilou e rodou inteiro no PostgreSQL do LIVE (fim da pendência de compilação da Rodada A). Cenários 1–15 aprovados, inclusive: identidade simulada conferida por `auth.uid()` em cada passo (B1 da auditoria); primeira fotografia = valor real; não retroatividade; idempotência; lacuna e retomada; mudança de objetivo e "Variação nas gerações mantidas"; redução; histórico × agora; versão da regra; falha real com identidade limpa; arquivada; isolamento (anon, `service_role`, sem identidade, outra conta, **membro da coleção compartilhada — testado**, titular de Set, titular); cascata; R2-F intacto dentro da transação.

**Medições (dentro da transação):** rotina diária sem escrita 139 ms (1 coleção, inclui a primeira execução das leituras); um fechamento com escrita 20,6 ms; leitura do histórico pelo titular 1,7 ms.

**Reversão e ausência de efeito persistente (leitura no LIVE depois da execução, conector, transação somente leitura):**
- Tabelas da P8-H 0/0/0/0; nenhuma execução `OUTSIDE_WINDOW` restou (o cenário 2 a gravou dentro da transação).
- Nenhum job da P8-H; 5 jobs no LIVE, os mesmos de antes.
- Fundação: md5 das 3 funções = arquivo; `SECURITY DEFINER` e `search_path` vazio; ACL inalterada (rotinas só `postgres`; leitura `postgres` + `authenticated`); 4 tabelas com RLS, 0 políticas, ACL só `postgres`.
- Protegidos: `dependencias_md5 = 82ed5198…` (5188, 5201, R2-F rotina, leitura e job) igual ao PRE da B1; dados do R2-F 17/9/23, inalterados.
- Dados exercitados e desfeitos: coleção Pokédex `ACTIVE` com `archived_at` nulo e `updated_at` de 29/11 (o arquivamento do cenário 13 não persistiu); 9/9 gerações ativas com `updated_at` de 05/09 (a desativação do cenário 12 não persistiu); escopo com 9 gerações (cenário 8 desfeito); vínculos presentes, o mais recente às 20h27 de 30/11, antes da execução (as remoções dos cenários 9–10 não persistiram).

**Defeitos demonstrados:** nenhum, nem no harness nem nas funções da 5401.

**Não executados:** 5402, N1/N2, qualquer captura real. Próximo passo: 5402 (`P8H_SCHEDULE_MANIFEST.txt`, sha256 `d34615d0ddf063c50550477c2a4199e2adfa52bd8123a3394016d581b079db4f`), com autorização própria; depois N1 e N2, sem nenhuma execução manual da rotina entre a 5402 e o N2.

## 15. Rodada B3 — agendamento 5402 (2026-12-01)

| Item | Evidência | Resultado |
|---|---|---|
| Execução | executor v1.4, `postgres`, CLI `supabase@3.2.0`, LIVE `mimikyu-core`; registro `run-20261201T004533Z` (fora do repositório) | — |
| Manifesto | `P8H_SCHEDULE_MANIFEST.txt`, sha256 `d34615d0ddf063c50550477c2a4199e2adfa52bd8123a3394016d581b079db4f` (o aprovado) | conferido |
| Passo 1 — POST (gate) | os 13 controles `true`; `tabelas_vazias`, `job_ausente`; `dependencias_md5 = 82ed5198…` | **PASS** |
| Passo 2 — 5402 (write) | sha256 `842d8704…7c21`; 00:45:38.537Z → 00:45:42.651Z; exit 0; saída `agendado = true`; precheck e postcheck internos passaram | **PASS** |
| Passo 3 — POST do agendamento (gate) | `job_p8h_conforme`, `um_job_p8h`, `r2f_job_intacto`, `corpos_md5_ok` = `true`; `dependencias_md5 = 82ed5198…` | **PASS** |
| Resultado do executor | "PASS (todos os passos concluídos e gates aprovados)" | **PASS** |

**Instante de ativação:** transação da 5402 entre 2026-12-01T00:45:38.537Z e 00:45:42.651Z (registro do executor) = **30/11, 21h45 de Brasília**.

**Conferência independente por leitura (depois da execução):**
- Job: exatamente um `pokedex-progress-daily-capture` — id 209, `10 3 * * *`, ativo, papel `postgres`, banco `postgres`, md5 do comando `1d7158ab6e9f5265f267a72c74b8371e` (= arquivo). Um único job cita a rotina; 6 jobs no LIVE (5 anteriores + este). Ainda nenhuma execução registrada em `cron.job_run_details`.
- Fundação: md5 das 3 funções = arquivo; `SECURITY DEFINER`, `search_path` vazio; ACL inalterada; 4 tabelas com RLS, 0 políticas, ACL só `postgres`.
- Registros: 0/0/0/0 — nenhuma fotografia, cobertura ou execução antes do primeiro fechamento automático.
- Protegidos: 5188, 5201, rotina e leitura do R2-F e job do R2-F (`6b82e8d0…|5 3 * * *|true|postgres`) no canônico; dados do R2-F 17/9/23.

**Cópia canônica:** `database/schema/5402_schedule_pokedex_progress_capture.sql` = arquivo aplicado, diferindo só no bloco Status (md5 do comando conferido).

**Próximo:** primeiro fechamento automático em 01/12 às 00h10 de Brasília (03h10 UTC), dia de referência 30/11; janela de validade até 03h00. **N1** (`P8H_N1_MANIFEST.txt`) a partir de 03h15 de 01/12, de preferência pela manhã; **N2** (`P8H_N2_MANIFEST.txt`) a partir de 03h15 de 02/12. Nenhuma execução manual de `internal.capture_pokedex_progress()` até o N2.

## 16. Observação N1 — primeiro fechamento automático (2026-12-01)

**Execução:** executor v1.4 no Windows, papel `postgres`, CLI `supabase@3.2.0`, LIVE `mimikyu-core`; manifesto `P8H_N1_MANIFEST.txt`, sha256 `9fec46b3…f745` (o aprovado); arquivo `P8H_N1_readonly.sql` sha256 `dff34b64…9ede`, modo `gate`, `--read-only`. Registro `run-20261202T021341Z` (fora do repositório): passo 1 de 02:13:41.835Z a 02:13:50.943Z (= 01/12, 23h13 de Brasília, dentro do dia de validade do N1), exit 0, gate sem motivos; resultado "PASS (todos os passos concluídos e gates aprovados)".

| Controle (`p8h_n1`) | Valor |
|---|---|
| `executor` | `postgres` |
| `job_conforme` · `cron_execucao_do_dia` · `cron_sucesso` · `captura_ligada_ao_cron` | `true` |
| `sem_captura_fora_do_job` · `sem_tentativa_repetida` · `execucao_valida` · `dentro_da_janela` | `true` |
| `balanco` · `sem_falha` · `uma_fotografia_inicial` · `cobertura_de_um_dia` · `vetor_coerente` · `r2f_job_intacto` | `true` |
| `execucoes_captura` · `execucoes_job` · `job_ultimo_status` · `ms_ultima` | 1 · 1 · `succeeded` · 118 ms |

**Conferência complementar por leitura (conector, 01/12 23h14 de Brasília; evidência, não substitui o gate):**
- Job 209 `pokedex-progress-daily-capture`: `10 3 * * *`, ativo, `postgres`, md5 do comando `1d7158ab…` (= 5402). 6 jobs no LIVE (inalterado desde a B3).
- `pg_cron`: uma execução, runid 56802, `succeeded`, 2026-12-01T03:10:00.147Z → 03:10:00.312Z (00h10 de Brasília).
- Captura: uma execução, dia de referência **30/11**, `COMPLETED`, 03:10:00.190Z → 03:10:00.308Z — começou **dentro** do intervalo da execução do job; esperado 1, processado 1, ignorado 0, falha 0, atrasado 0.
- Fotografia inaugural: 1 coleção, 30/11, `opens_coverage = true`, 459 de 1.025 espécies; vetor com 9 gerações, todas no objetivo, somando 1.025 (= total). O valor atual na página (478) é posterior e não entra neste fechamento.
- Cobertura: um intervalo 30/11 → 30/11.
- Nenhuma captura manual nem repetida (uma execução de captura, ligada à única execução do job).
- Fundação 5401: md5 das 3 funções = arquivo; 4 tabelas com RLS e 0 políticas.
- Protegidos: `dependencias_md5 = 82ed51988aec64f574060070bd301fa4` — igual ao PRE/POST da B1 e ao POST da B3 (5188, 5201, rotina, leitura e job do R2-F intocados).

**Parecer N1: PASS.** O primeiro fechamento automático ocorreu pelo `pg_cron`, na janela, com uma fotografia inaugural coerente e sem execução manual.

**Próximo:** **N2** (`P8H_N2_MANIFEST.txt`, sha256 `1d09e7b7…da155`) depois do segundo fechamento automático (02/12, 00h10 de Brasília; referência 01/12), **a partir de 03h15 e antes de 00h00 de 02/12** (a consulta é relativa ao dia de Brasília), com autorização específica. Até lá, nenhuma execução manual de `internal.capture_pokedex_progress()`.

## 17. Pendência N2 e encerramento da entrega (2026-12-01)

**Decisão do proprietário:** encerrar a entrega de desenvolvimento da P8 e avançar para a P9 sem aguardar o N2. **A decisão não dispensa o N2**: a P8-H fica **parcialmente homologada — N2 pendente**.

| Item | Valor |
|---|---|
| Manifesto | `P8H_N2_MANIFEST.txt`, sha256 `1d09e7b71ff1afa85aca796a6e87b24b2fefbe30ac4e71d3cda04c212c6da155` |
| Arquivo | `P8H_N2_readonly.sql`, sha256 `b4aaae6bbac50d01c35a3044f8ad2abf9822c1170972d8dcce81cc7771176f0b`, modo `gate` |
| Situação | autorizado pelo proprietário, **não executado** |
| Dependência | segundo fechamento automático real — 02/12/2026, 00h10 de Brasília, referência 01/12 |
| Janela de validade | 02/12/2026, 03h15–23h59 de Brasília (consulta relativa ao dia de Brasília) |
| Janela expirada | não executar o manifesto fora da validade; reavaliar o protocolo (ex.: N2 com dias de referência fixos, novo manifesto e nova auditoria), com autorização própria |
| Controle operacional | nenhuma execução manual de `internal.capture_pokedex_progress()` até o N2 |

**Critério de encerramento:** N2 PASS pelo executor oficial — duas execuções automáticas `succeeded`, uma por dia; cada captura dentro da sua execução do job; cobertura contínua 30/11–01/12; fotografia inaugural preservada e segunda fotografia só se houve mudança; sem captura manual nem duplicidade; 5401, 5188, 5201 e R2-F intactos. Só então a P8-H passa a homologada operacionalmente.
