/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: EMERGÊNCIA - retomar novas interações da Rede (network_connection_suspended → false)
Versão......: 1.0 (CI-OPEN-02, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5429.py (não editar).
Uso........: incidente grave, com autorização do proprietário, pelo manifesto CI_OPEN_RESUME_MANIFEST.txt.
Efeito.....: devolve o estado normal da Rede aberta.
Mantém.....: portas de descoberta e conversas, documentos, aceites e dados; nada é apagado.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if coalesce(public.network_connection_suspended(), false) = false then
    raise exception 'EMERGÊNCIA: suspensão já está desligada; nada alterado';
  end if;
end
$pre$;

-- Suspensão administrativa global da Rede (5424): desligada (estado normal). Só muda por migration.
create or replace function public.network_connection_suspended()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select false
$fn$;

do $chk$
begin
  if public.network_connection_suspended() is distinct from false then
    raise exception 'EMERGÊNCIA: estado inesperado';
  end if;
  if has_function_privilege('anon', 'public.network_discovery_open()', 'EXECUTE') then raise exception 'EMERGÊNCIA: network_discovery_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_discovery_open()', 'EXECUTE') then raise exception 'EMERGÊNCIA: network_discovery_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_conversations_open()', 'EXECUTE') then raise exception 'EMERGÊNCIA: network_conversations_open executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_conversations_open()', 'EXECUTE') then raise exception 'EMERGÊNCIA: network_conversations_open executável por authenticated'; end if;
  if has_function_privilege('anon', 'public.network_connection_suspended()', 'EXECUTE') then raise exception 'EMERGÊNCIA: network_connection_suspended executável por anon'; end if;
  if has_function_privilege('authenticated', 'public.network_connection_suspended()', 'EXECUTE') then raise exception 'EMERGÊNCIA: network_connection_suspended executável por authenticated'; end if;
end
$chk$;

commit;
