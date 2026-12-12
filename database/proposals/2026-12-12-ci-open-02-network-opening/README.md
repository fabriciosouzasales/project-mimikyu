# CI-OPEN-02 — Abertura da Rede de Conexão Inteligente aos usuários existentes (5429) — Rodada A

**Estado (2026-12-12): PACOTE PREPARADO. NADA EXECUTADO.** Nenhum SQL no LIVE, nenhum documento publicado, nenhuma
porta aberta, nenhum papel concedido, sem commit. A execução exige autorização expressa do proprietário (STD-005).

Resolve os dois bloqueadores do parecer `CI-OPEN-01 v2.0`:

| Bloqueador | Resolução neste pacote |
|---|---|
| `WISHLIST_MATCHING` não publicado e sem controle (5422/5423/5424 exigem a autorização) | texto `rede-lista-desejos-2026-12.md` sem marcador; entrada no catálogo do site; sha256 no registro; publicação pela 5429; interruptor em Configurações → Rede (desligado por padrão, `grant_`/`revoke_my_network_consent`, 5409) |
| Termos e Política publicados (2026-12) sem conversas, denúncias e moderação | versão **2026-12.2** das minutas existentes, sem marcadores; publicadas pela 5429; quem participa fica em "requer atenção" até registrar os novos textos (regra homologada) |

## 1. O que a 5429 faz (transação única)

1. Confere o estado homologado: portas fechadas, suspensão desligada, exatamente os 3 documentos da 5418 com o sha256 do
   LIVE, portas sem `EXECUTE` para `anon`/`authenticated`. Qualquer divergência: exceção, nada alterado.
2. Termos e Política **2026-12 → RETIRED** (`retired_at`); nenhuma linha apagada. Aceites (`network_consent`) e eventos
   (`network_consent_event`) não são tocados — o histórico continua apontando para a versão aceita.
3. Publica **Termos 2026-12.2**, **Política 2026-12.2** e **WISHLIST_MATCHING 2026-12** com o mesmo sha256 do site.
   A Declaração de maioridade 2026-12 continua vigente (não mudou).
4. Redefine só `network_discovery_open()` e `network_conversations_open()` para `true` (mesma assinatura, `immutable`,
   `search_path = ''`; `create or replace` preserva dono e privilégios). `network_connection_suspended()` fica `false`.
5. Confere tudo de novo dentro da transação.

Não muda nenhuma outra função, tabela, política RLS, privilégio, participação ou autorização. Bloqueios, denúncias,
restrições individuais, privacidade geográfica (D-26), limites (D-27), retenção e isolamento seguem as funções
homologadas 5409–5428, que já consultam as portas.

**Efeito para o usuário:** participação continua voluntária e desligada por padrão. Quem já participava precisa
aceitar os Termos 2026-12.2 e confirmar a leitura da Política 2026-12.2 para voltar a "Participando"; até lá não
aparece para ninguém e não interage. A autorização da Lista de desejos é opcional: sem ela a pessoa segue na Rede, mas
não busca oportunidades nem envia solicitações a partir delas (pode receber solicitações e conversar).

## 2. Arquivos

| Arquivo | Papel |
|---|---|
| `build_5429.py` | gerador determinístico de tudo abaixo + registro do site; `--check` confere arquivos e controles |
| `CI_OPEN_PRE_readonly.sql` | gate PRE (estado homologado antes) |
| `5429_open_network.sql` | migration única de abertura |
| `CI_OPEN_POST_readonly.sql` | gate POST (documentos e portas abertas; ninguém ativo sem novo aceite) |
| `CI_OPEN_MANIFEST.txt` | PRE → 5429 → POST |
| `CI_OPEN_STATE_OPEN/CLOSED/SUSPENDED_readonly.sql` | gates de estado da reversão e da emergência |
| `ROLLBACK_5429_close_network.sql` + `CI_OPEN_CLOSE_MANIFEST.txt` | reversão operacional: fechar as portas (§5) |
| `EMERGENCY_suspend_interactions.sql` + `CI_OPEN_SUSPEND_MANIFEST.txt` | emergência: suspender novas interações (§6) |
| `EMERGENCY_resume_interactions.sql` + `CI_OPEN_RESUME_MANIFEST.txt` | emergência: retomar |
| `PACKAGE_SHA256SUMS.txt` | inventário de integridade (inclui os textos e o registro do site) |

Todos os gates: um único `SELECT`, sem `$`, booleanos de primeiro nível. Chaves `*_md5` comparadas entre os gates do
mesmo manifesto pelo executor: `funcoes_md5` (todas as funções `public` exceto as 3 portas — prova que nada mais mudou),
`portas_acl_md5`, `participacoes_md5`, `consentimentos_md5`, `eventos_consentimento_md5` (prova que nenhum aceite foi
apagado ou alterado). Contagens informativas: `participantes`, `participantes_ativos`, `ativos_com_exemplar_disponivel`.

## 3. Publicação coordenada site → banco

O site deste pacote é compatível com o banco **antes e depois** da 5429 (catálogo com 2026-12 e 2026-12.2; a versão
aceitável é sempre a `PUBLISHED` no banco; o interruptor da Lista de desejos só aparece quando o banco a publica).
Por isso a ordem elimina a janela sem interface de consentimento:

1. **Site primeiro.** Commit e deploy da versão com este pacote (registro `published.generated.ts`, textos 2026-12.2,
   catálogo, interruptor). Conferir em produção que `/legal/rede/termos/2026-12.2`, `/legal/privacidade/2026-12.2` e
   `/legal/rede/lista-de-desejos/2026-12` abrem (o site só serve texto cujo sha256 confere). Os textos ficam legíveis,
   mas ainda não vigentes: o banco continua com 2026-12 e as portas fechadas.
2. **PRE informativo.** Na saída do PRE, conferir `ativos_com_exemplar_disponivel`. Se houver participantes além das
   contas de teste que disponibilizaram cartas sob o aviso "ninguém vê suas cartas por enquanto", avisá-los antes de
   seguir (regra 8 do piloto, §21.11).
3. **Banco.** Executor STD-005 com `CI_OPEN_MANIFEST.txt` (PRE → 5429 → POST). STOP em qualquer divergência.
4. Se o POST falhar só por uma chave `*_md5` de consentimento, alguém agiu entre PRE e POST: STOP e analisar antes de
   qualquer outra execução (não repetir).

Se o deploy do site falhar, não executar o banco. Se o banco falhar, a transação desfaz tudo e o site continua correto
com o estado anterior.

## 4. Verificações locais (2026-12-12)

| Verificação | Resultado |
|---|---|
| `python -B build_5429.py --check` | PASS — arquivos = gerador; controles do pacote (gates só leitura; escrita só em `network_consent_document` e nas portas permitidas) |
| sha256 dos textos 2026-12 já publicados | idênticos ao LIVE (o gerador recusa se mudarem) |
| testes `lib/legal`, `lib/network`, `lib/conexao` | ver relatório da rodada |
| TypeScript / ESLint dos arquivos alterados | ver relatório da rodada |
| build Next.js | não executável no sandbox (binário SWC ausente) — rodar `npm run build` em `web/` |

Sem execução em PostgreSQL: a sintaxe e o efeito da 5429 só ficam provados na execução autorizada (o PRE/POST e as
conferências internas da transação são a prova). Os harnesses 5909–5915 já exercitaram as funções com as portas
abertas dentro de transações desfeitas; nada aqui as altera.

## 5. Reversão operacional (fechar a Rede)

`CI_OPEN_CLOSE_MANIFEST.txt`: gate "aberta" → `ROLLBACK_5429_close_network.sql` (portas → `false`) → gate "fechada".
Volta ao estado homologado anterior das portas. **Não** despublica documentos nem apaga aceites, autorizações,
conexões, conversas ou dados (com usuários reais, apagar não é reversão). Só com autorização expressa.

## 6. Interrupção emergencial (incidente grave)

`CI_OPEN_SUSPEND_MANIFEST.txt`: gate "aberta" → `EMERGENCY_suspend_interactions.sql`
(`network_connection_suspended()` → `true`, controle homologado da 5424/5425) → gate "suspensa". Para novas
solicitações, aceites e mensagens; leitura, histórico, bloqueio, denúncia e moderação continuam. Retomar:
`CI_OPEN_RESUME_MANIFEST.txt`. Nenhum mecanismo novo: só a função que já existe.

## 7. Moderação (procedimento existente; nada concedido nesta rodada)

- Funções: `admin_grant_network_moderator(p_user, p_can_identify, p_reason)` (5427) e
  `admin_grant_appeal_reviewer(p_user, p_reason)` (5428); revogação pelas `admin_revoke_*`.
- Exigências homologadas: chamada por conta de **administrador autenticado** (`auth.uid()` em `admin_user`); motivo de
  10–500 caracteres; **autoconcessão recusada**; revisor precisa já ser moderador; revisão sempre por pessoa diferente
  de quem decidiu e fora das partes; toda concessão registrada (`network_moderator_event`, `network_sanction_audit`).
- Não há tela de concessão: chamar a função na sessão do administrador (por exemplo, `supabase.rpc(...)` no navegador
  autenticado). Pelo SQL Editor não funciona (`auth.uid()` nulo → `NOT_AUTHENTICATED`).
- Com uma só pessoa moderadora, só advertências são possíveis (suspensão, cautelar e encerramento exigem revisor).
- **Ação do proprietário:** confirmar que `suporte@mmkyu.com.br` recebe mensagens (envio de teste).

## 8. Roteiro de uso real (duas contas existentes, com consentimento delas)

1. A e B: e-mail confirmado, localização e apelido; Configurações → Rede: aceitar Termos 2026-12.2, confirmar a
   Política 2026-12.2, declarar maioridade, ativar. A liga "Usar minha Lista de desejos…".
2. B: Acervo → Preparar cartas para troca → disponibilizar um exemplar livre da carta X.
3. A: carta X na Lista de desejos → Buscar troca → ver o apelido de B (sem endereço, CEP ou quantidade).
4. A envia a solicitação; B aceita em Solicitações.
5. Os dois trocam mensagens em Conversas.
6. Conferir que Bloquear e Denunciar estão visíveis na conversa e no perfil — sem acionar.
7. A desliga a autorização da Lista de desejos: continua na Rede; Buscar troca passa a pedir a autorização.
