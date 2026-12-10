/*
CI-04a — diagnóstico de divergência dos gates (LOW-01). SOMENTE LEITURA (um SELECT, modo read). NÃO EXECUTADO.
Uso: só depois de um STOP do POST por chave *_md5 de DADOS (dados_rede_md5, dados_troca_desejos_md5, exemplares_md5).
Não aprova nada e não substitui o gate: classifica a causa provável para a decisão do proprietário.
- 'atividade_recente': quantas linhas de cada tabela foram criadas/alteradas nos últimos 30 minutos (atividade normal
  de usuários entre o PRE e o POST explica a divergência dos md5 de dados).
- 'objetos_5422_tocam_dados': a 5422 não tem nenhuma instrução que grave nessas tabelas (verificado estaticamente);
  aqui confere-se que as tabelas novas seguem vazias.
Se a estrutura (estrutura_existente_md5) ou as funções (funcoes_existentes_md5) divergirem, NÃO é atividade normal:
STOP de integridade, investigar.
*/
select jsonb_build_object(
  'somente_leitura', true,
  'executor', current_user,
  'atividade_recente', jsonb_build_object(
    'physical_card', (select count(*) from public.physical_card x where x.updated_at > now() - interval '30 minutes' or x.created_at > now() - interval '30 minutes'),
    'trade_availability', (select count(*) from public.trade_availability x where x.classified_at > now() - interval '30 minutes'),
    'card_wishlist_entry', (select count(*) from public.card_wishlist_entry x where x.created_at > now() - interval '30 minutes'),
    'network_participation', (select count(*) from public.network_participation x where x.updated_at > now() - interval '30 minutes'),
    'network_consent', (select count(*) from public.network_consent x where x.granted_at > now() - interval '30 minutes'),
    'network_consent_event', (select count(*) from public.network_consent_event x where x.recorded_at > now() - interval '30 minutes'),
    'collector_location', (select count(*) from public.collector_location x where x.updated_at > now() - interval '30 minutes')),
  'tabelas_novas_vazias', (select count(*) from public.network_opportunity_query) = 0
    and (select count(*) from public.network_opportunity_reveal) = 0
    and (select count(*) from public.network_opportunity_hidden) = 0
    and (select count(*) from public.network_opportunity_view) = 0,
  'descoberta_fechada', not coalesce(public.network_discovery_open(), true)
) as ci04a_divergencia;
