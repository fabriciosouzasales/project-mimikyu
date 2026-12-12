/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: ROLLBACK 5429 - fechar a Rede (reversão operacional das portas)
Versão......: 1.0 (CI-OPEN-02, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5429.py (não editar).
Uso........: só com autorização expressa, pelo manifesto CI_OPEN_CLOSE_MANIFEST.txt (gates antes e depois).
Efeito.....: network_discovery_open() e network_conversations_open() → false (estado homologado anterior). Novas
              buscas, solicitações, aceites e mensagens param; históricos e leituras seguem as regras homologadas.
Mantém.....: documentos publicados, aceites, autorizações, conexões, conversas e dados — nada é apagado. Para só
              interromper interações por incidente, preferir EMERGENCY_suspend_interactions.sql.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if not coalesce(public.network_discovery_open(), false) or not coalesce(public.network_conversations_open(), false) then
    raise exception 'ROLLBACK 5429: a Rede não está aberta; nada alterado';
  end if;
end
$pre$;

-- Porta da descoberta (5409): fechada pela reversão da 5429. Só muda por migration.
create or replace function public.network_discovery_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

-- Porta das conversas reais (5425): fechada pela reversão da 5429. Só muda por migration.
create or replace function public.network_conversations_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

do $chk$
begin
  if public.network_discovery_open() or public.network_conversations_open() then
    raise exception 'ROLLBACK 5429: portas não fecharam';
  end if;
  if has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE') then raise exception 'ROLLBACK 5429: network_discovery_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE') then raise exception 'ROLLBACK 5429: network_discovery_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE') then raise exception 'ROLLBACK 5429: network_conversations_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE') then raise exception 'ROLLBACK 5429: network_conversations_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE') then raise exception 'ROLLBACK 5429: network_connection_suspended executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE') then raise exception 'ROLLBACK 5429: network_connection_suspended executável por authenticated'; end if;
end
$chk$;

commit;
