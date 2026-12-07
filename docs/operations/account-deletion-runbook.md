# Procedimento operacional — exclusão administrativa de conta (P1)

| Campo | Valor |
|---|---|
| **Estado** | DISPONÍVEL — 5417 no LIVE (`run-20261207T200522Z`, 2026-12-07); primeira exclusão real pendente de validação operacional. |
| **Pacote** | `database/proposals/2026-12-07-p1-account-deletion/` |
| **Quem executa** | o proprietário (operador), pelo executor STD-005 e pelo painel do Supabase |
| **Escopo** | uma conta por vez; sem interface, sem autoexclusão, sem automação, sem lote |

A exclusão **só está concluída depois da Fase C**. Até lá, a conta fica bloqueada e o pedido aparece como aberto.

## 0. Pedido

1. O pedido chega por **privacidade@mmkyu.com.br**, vindo do e-mail da conta ou do responsável vinculado (contas de menores).
2. **Responder em até 5 dias úteis**, informando que o pedido foi recebido e que a conta será bloqueada. Não informar prazo de efetivação.
3. Conferir a identidade do solicitante: o e-mail de origem é o da conta, ou o do responsável registrado no vínculo. Em caso de dúvida, confirmar por um segundo canal.
4. Anotar uma **referência** (assunto e data do e-mail) e a **data do pedido**. Não anotar dados pessoais no repositório.

## Fase A — suspensão do acesso

```powershell
cd "<repositório>\database\proposals\2026-12-07-p1-account-deletion"
python -B build_p1.py bind --fase A --usuario <username> --referencia "<ref>" --pedido-em AAAA-MM-DD --operador "<nome>" --janela-token <minutos>
cd ..\..\..
powershell -ExecutionPolicy Bypass -File scripts\v1-13\Invoke-ReviewedSql.ps1 -Repo . `
  -Manifesto <caminho do MANIFEST.txt impresso> -Projeto qjfutqujxrbzgrtkpgkg -ShaManifestoEsperado <sha impresso>
```

- **Antes de gerar:** no painel do Supabase, confira a **validade do token de acesso** (Authentication → configurações de sessão/JWT; padrão 3600 s). Use `--janela-token` = essa validade em minutos + 5 (mínimo 60).
- **O que a suspensão garante:** bloqueia **novos** logins e a renovação de tokens, e encerra as sessões. **Não** invalida tokens de acesso já emitidos: até expirarem, o titular ainda consegue operar. Tudo o que ele fizer nesse intervalo é removido na Fase B, e o banco só aceita a Fase B depois da janela, quando não resta token válido.
- **PRE:** a conta existe, não é administrador e não tem pedido aberto.
- **WRITE:** bloqueia novos logins e renovações (`banned_until`), encerra as sessões e abre o pedido com a janela.
- **POST:** pedido suspenso, acesso bloqueado e sem sessões. Anotar o **`pedido_id`**.
- Se o responsável de um menor pediu a exclusão, revogar também o vínculo no cartão de Usuários, com o motivo do pedido.
- **Desistência antes da Fase B:** `p1_cancel_account_deletion(pedido, motivo, operador)` devolve o acesso (um arquivo WRITE de uma linha, pelo executor).

## Fase B — expurgo dos dados de colecionismo (depois da janela registrada na Fase A)

```powershell
python -B build_p1.py bind --fase B --pedido <id> --usuario <username> --operador "<nome>"
# executor com o MANIFEST.txt e o sha impressos
```

- **PRE:** pedido suspenso, usuário confere, janela cumprida, acesso bloqueado. Também mostra quantas coleções e exemplares serão removidos e quantos acabamentos em coleções de outra conta serão reatribuídos.
- **WRITE:** remove, em transação única e na ordem segura, alocações, exemplares, fichários, coleções, locais, operações em lote e inventário. A evidência do responsável é conservada: o vínculo fica encerrado, ganha um pseudônimo e o prazo de guarda (12 meses).
- **Dados de outra conta não são apagados nem bloqueiam:**
  - acabamento de Master Set adotado pelo titular numa coleção alheia: a atribuição passa ao dono da coleção;
  - exemplar do titular numa coleção ou posição alheia: o vínculo sai junto com o exemplar, e a coleção e o fichário do outro ficam;
  - exemplar de outra conta numa coleção ou fichário do titular: o vínculo sai, e o exemplar continua no inventário do dono;
  - as contagens ficam registradas no pedido.
- **Recusas que não alteram nada:**
  - `THIRD_PARTY_INCONSISTENCY`: um local do titular usado por coleção de outra conta, o que não deveria existir. Tratar como defeito antes de repetir.
  - `TOO_EARLY`: aguardar a janela registrada.
  - `USERNAME_MISMATCH` / `ACCESS_NOT_BLOCKED`: conferir o pedido.
- **POST:** pedido expurgado, sem inventário nem coleções, acesso ainda bloqueado. `storage_pendente` indica quantos arquivos ainda faltam remover.

## Etapa manual — Storage e Authentication (painel do Supabase)

1. **Storage:** nos buckets `avatars`, `binder-slot-image` e `collection-cover`, apagar a pasta com o identificador do usuário (o mesmo id mostrado em Authentication → Users). Não apagar nada de outras pastas.
2. **Authentication:** em Users, localizar o usuário (bloqueado) e **excluir o usuário**. O banco remove em cascata o perfil, a lista de desejos, os favoritos, a localização, a Rede, o histórico etário, os aceites, as atividades e as participações em coleções de terceiros.
3. **Se uma das duas falhar:** o pedido continua `PURGED` e a conta continua bloqueada. Repetir a etapa que falhou. A Fase C recusa enquanto restar algo.

## Fase C — conclusão

```powershell
python -B build_p1.py bind --fase C --pedido <id> --operador "<nome>"
# executor
```

- **PRE:** pedido expurgado, Authentication sem o usuário e Storage sem arquivos dele.
- **WRITE:** confere que não restam dados (perfil, inventário, coleções, idade, vínculo ativo) e conclui o pedido. O id do usuário é anulado e fica só o pseudônimo.
- **Recusas:** `AUTH_PENDING`, `STORAGE_PENDING` ou `RESIDUAL_DATA`. Voltar à etapa correspondente.
- Só então responder ao solicitante que a exclusão foi **concluída**.

## Guarda e descarte

- **Ficam guardados:**
  - o pedido, com pseudônimo, referência, datas, operador e contagens;
  - a evidência mínima do responsável (nome, e-mail, relação, versão do termo, data, referência), durante o vínculo e por 12 meses após o encerramento.
- **Pseudônimo não é anonimização:** o pseudônimo (sha256 do id) é dado pessoal pseudonimizado.
- **Descarte manual periódico (sugestão: mensal):** `p1_purge_expired_evidence(operador)` pelo executor. Remove as evidências vencidas e os pedidos encerrados há mais de 12 meses.

## Arquivos

Os arquivos gerados por `bind` contêm o nome de usuário. Ficam em `database/operations/account-deletion/bound/`, **fora do git**, e podem ser apagados depois da Fase C. O registro do executor fica em `%USERPROFILE%\Downloads\mmkyu-runs\`.
