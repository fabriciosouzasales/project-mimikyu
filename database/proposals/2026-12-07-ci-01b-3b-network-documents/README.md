# CI-01B-3b — Publicação dos documentos da Rede — 5418

**Estado: IMPLANTADA NO LIVE — CI-01B-3b CLOSED (2026-12-07).** Execução `run-20261207T233534Z`, manifesto `REDE_DOCS_MANIFEST.txt` `7603b31faf0cd1ea01b51e394521da5010896e5ec36aadfa7aa82db172471438`: PRE PASS → 5418 exit 0 → POST PASS. Cópia canônica `database/schema/5418_publish_network_documents.sql` idêntica ao executado (`de26c303…3eaa0`). Web `0a56576` (Vercel Ready). Homologação funcional do proprietário em produção: documentos 2026-12 publicados; aceite, ciência e declaração 18+ registrados; ativar, pausar, retomar e sair PASS; conta de homologação terminou DESLIGADA; descoberta fechada.

## Decisões do proprietário (2026-12-07)

- Alternativa 2(a): só os registros exigidos para a adesão à Rede; documentos gerais do cadastro (5413) não são publicados.
- Versão `2026-12`; controlador Fabrício de Souza Sales, pessoa física.
- Rede gratuita e voluntária; sem marketplace, pagamentos ou intermediação de vendas.
- Sem foro exclusivo que restrinja direitos do consumidor.
- Canal privacidade@mmkyu.com.br, sem nomeação formal de encarregado; comunicações e denúncias pelo suporte.
- Aceite, ciência e declaração continuam registros distintos; restrições etárias e descoberta fechada preservadas.

## Textos canônicos

`web/content/legal/rede-termos-2026-12.md`, `privacidade-2026-12.md`, `rede-maioridade-2026-12.md`. Publicação sob responsabilidade do controlador, sem revisão jurídica externa.

## Fatos conferidos e confirmados pelo proprietário

- Supabase: região `sa-east-1` (São Paulo).
- Plano Pro: cópias diárias por 7 dias, segundo a documentação do Supabase.
- Vercel Speed Insights: presente em `web/app/layout.tsx`.
- Rastreadores de marketing: nenhum no código.
- Retenção: das regras implantadas (5409, 5413–5417).
- E-mails de autenticação: Zoho ZeptoMail (SMTP homologado pelo proprietário); caixas suporte@ e privacidade@ no Zoho Mail.
- Vercel Functions em `gru1` (São Paulo); rede de distribuição e métricas do Vercel e serviços Zoho podem tratar dados fora do Brasil (EUA) — a Política informa o fato e a sujeição aos termos de proteção de dados dos prestadores, sem declarar mecanismo específico do art. 33 da LGPD.

## Geração (depois das confirmações)

`python -B build_5418.py` gera de uma vez, a partir dos mesmos bytes:

- `web/lib/legal/published.generated.ts` (o site aprova as três versões e as páginas `/legal/...` passam a existir em produção);
- a migration `5418_publish_network_documents.sql` (três versões PUBLISHED com o mesmo sha256);
- PRE, POST, `ROLLBACK_5418.sql` (só sem registros de adesão) e `REDE_DOCS_MANIFEST.txt`.

## Verificação

`static_check_5418.py`: 9 verificações, 0 falhas. Confere o pipeline numa cópia temporária confirmada, o mesmo sha no banco e no site, a migration sem documentos gerais nem participação, os gates somente leitura e o rollback condicionado.

## Hashes dos textos (sha256 dos arquivos)

| Documento | Arquivo | sha256 |
|---|---|---|
| Termos da Rede | `rede-termos-2026-12.md` | `182a72065a0400d3e45124f52330686e26574a17c9aaac412b15b15277211374` |
| Política de privacidade | `privacidade-2026-12.md` | `5e3b9853908faabac49d386967a2ec5b936300fd0fddbbeaaaa7eea75e3f0cfd` |
| Declaração 18+ | `rede-maioridade-2026-12.md` | `71c400114d9e91d4f27a3320c9dd6af605aebe71653fb6c95a77f104b7aa7ca8` |

| Arquivo do pacote | sha256 |
|---|---|
| `5418_publish_network_documents.sql` | `de26c303cbad48bf755ad57647b2b77840fd9d5ab993bf296fdfa0ae6e33eaa0` |
| `REDE_DOCS_PRE_readonly.sql` | `cf0535aaec581b7116ab83694da14f47c754f3637f3d343e070f9c7539c28c8c` |
| `REDE_DOCS_POST_readonly.sql` | `ae20f21895f171d0b5f16683563e7816d9193861689bbb3d6c3ec9cc202d225f` |
| `REDE_DOCS_MANIFEST.txt` | `7603b31faf0cd1ea01b51e394521da5010896e5ec36aadfa7aa82db172471438` |
| `ROLLBACK_5418.sql` | `c39cc54047b81800bfc0ce100c50dcd48f2eff54b7d59fd14801ed51871157c5` |
| `build_5418.py` | `48687ad6b8003540fe62c8d15f49b1d0e36913c7a8ddf051b328ea21c795270f` |
| `static_check_5418.py` | `60250d4cb98329878029e3ed4e1094278817882f983fa1087d6a7ab71ab39ae3` |
