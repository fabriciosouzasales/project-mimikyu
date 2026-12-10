# Proposta de revisão — autorização `WISHLIST_MATCHING` (versão 2026-12)

**Estado: PROPOSTA LOCAL, NÃO PUBLICADA.**
- Este arquivo não é o documento vigente: o rascunho inerte continua sendo `web/content/legal/rede-lista-desejos-2026-12.md`, com o marcador `[[CONFIRMAR…]]` preservado e sem nenhuma alteração.
- Esta proposta não entra no catálogo do site, não tem sha256 aprovado, não vai para o gerador da 5418 e não permite aceite.
- A publicação depende de **revisão jurídica específica** (é uma base de consentimento, LGPD art. 7º, I, e art. 8º) e de autorização posterior do proprietário.

Origem: rodada CI-04a-A01 (2026-12-09), ajustes recomendados na prontidão (`CI-04a-READINESS-01`) e aprovados para preparação:
1. registro de concessão e de retirada;
2. pausa suspende e saída revoga;
3. só funciona quando o recurso for liberado;
4. exclusivo para maiores de 18 anos;
5. finalidade limitada, opcional e revogável sem sair da Rede;
6. compromissos de privacidade aprovados preservados.

---

# Autorização de uso da Lista de Desejos na Rede de Conexão Inteligente

Versão 2026-12. Vale a partir da data de publicação registrada no MMKYU.

## Texto da autorização

> **Autorizo o MMKYU Collector a utilizar as cartas da minha Lista de Desejos para identificar oportunidades de troca com outros participantes elegíveis da Rede. Minha lista completa não será exibida a outros colecionadores. Posso retirar essa autorização nas Configurações.**

## O que significa

- Esta autorização é **opcional** e começa **desmarcada**. Sem ela, nenhuma carta da sua Lista de Desejos é usada para encontrar oportunidades na Rede.
- Com ela, o MMKYU compara as cartas da sua Lista de Desejos com exemplares que outros participantes elegíveis disponibilizaram para troca, para mostrar **a você** quem tem a carta que você procura.
- **As oportunidades só aparecerão quando esse recurso for liberado na Rede.** Hoje a descoberta da Rede está fechada; a liberação será avisada no MMKYU antes de começar. Autorizar agora não mostra nada a ninguém.
- **Outros colecionadores não veem a sua Lista de Desejos**, nem completa nem em parte, por causa desta autorização. Ninguém é avisado de que você deseja uma carta só porque ela aparece nas suas oportunidades.
- Se você decidir enviar uma solicitação de contato a partir de uma oportunidade, a pessoa que recebe saberá qual carta motivou o pedido. Isso acontece porque **você** enviou a solicitação, não por causa desta autorização.
- Esta autorização **não** permite divulgar seus dados de contato (como e-mail ou telefone), sua localização exata ou o seu acervo, e **não** autoriza mostrar a outros participantes que você deseja cartas que eles disponibilizaram.
- O MMKYU registra quando você **dá** e quando você **retira** esta autorização, com a versão deste texto e as datas.
- Você pode retirar esta autorização a qualquer momento em **Configurações**, sem sair da Rede. A partir daí, sua Lista de Desejos deixa de ser usada para encontrar oportunidades.
- Enquanto a sua participação estiver **pausada**, nenhuma oportunidade é calculada para você. **Sair da Rede retira esta autorização automaticamente.**
- A autorização só pode ser dada por participantes da Rede, que é exclusiva para maiores de 18 anos.
- Dúvidas: **suporte@mmkyu.com.br**. Pedidos sobre seus dados pessoais: **privacidade@mmkyu.com.br**.

---

## Diferenças em relação ao rascunho inerte

| Trecho | Rascunho inerte | Proposta |
|---|---|---|
| Cabeçalho | Marcador `[[CONFIRMAR…]]` | Sem marcador nesta proposta. No arquivo vigente o marcador **permanece** até a revisão jurídica e a autorização. |
| Liberação | — | Novo item: as oportunidades só aparecem quando o recurso for liberado; autorizar agora não mostra nada a ninguém (coerente com Termos 2.2). |
| Registro | "registra apenas que você deu a autorização, a versão deste texto e a data" | "registra quando você dá e quando você retira…, com a versão deste texto e as datas" (coerente com `network_consent_event` GRANTED/REVOKED da 5409). |
| Pausa e saída | — | Novo item: pausa suspende o cálculo das oportunidades; sair da Rede retira a autorização (Termos 4.5; 5409 motivo LEAVE). |
| Texto literal da autorização | — | **Idêntico** ao §21.2 do contrato (não alterado). |
| Opcional, desmarcada, finalidade, não compartilhamento, contato, 18+, canais | — | Preservados sem mudança. |

## Pontos para a revisão jurídica

1. Se a base "consentimento" (art. 7º, I) e o texto atendem aos requisitos de consentimento livre, informado, inequívoco e para finalidade determinada (art. 8º), com revogação facilitada (art. 8º, §5º).
2. Se o registro das identidades já mostradas ao interessado (5422: `network_opportunity_reveal`, usado para o limite de 25 por carta e para a ocultação) precisa ser mencionado aqui ou na Política de privacidade. É um tratamento novo, de segurança e antiabuso, e envolve dados de outro participante. A Política §11 ainda não o descreve. **Recomendação: incluir na próxima versão da Política antes da abertura do piloto.**
3. Prazo de retenção desses registros (consultas, identidades reveladas, ocultações e o último filtro). Hoje:
   - as consultas com mais de 24 h são apagadas;
   - as identidades e as ocultações ficam enquanto a conta existir;
   - tudo é apagado com a exclusão da conta.

   Definir o prazo antes da abertura.
4. Nomenclatura: os Termos §7.2 falam em "recomendações" e este texto em "oportunidades". Alinhar numa futura versão dos Termos.
