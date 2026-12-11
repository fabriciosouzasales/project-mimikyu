/*
ROLLBACK da 5424 — remove SÓ o que a 5424 criou: o agendamento da retenção, dezesseis funções e as três tabelas
privadas (solicitações, conexões e notificações, com os dados delas). Nada da 5409, 5422 ou 5423 muda.
Gerado por build_ci03a.py (não editar). Só com autorização expressa, pelo executor (CI03A_ROLLBACK_MANIFEST.txt).
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.network_connection_request') is null or to_regclass('public.network_connection') is null or to_regclass('public.network_notification') is null
     or to_regprocedure('public.send_my_connection_request(uuid, uuid, uuid)') is null then
    raise exception 'ROLLBACK 5424: 5424 ausente ou incompleta — nada a desfazer';
  end if;
end
$pre$;

select cron.unschedule('network-requests-daily-purge');

drop function public.send_my_connection_request(uuid, uuid, uuid);
drop function public.accept_my_connection_request(uuid);
drop function public.refuse_my_connection_request(uuid);
drop function public.cancel_my_connection_request(uuid);
drop function public.list_my_connection_requests(text, integer, integer);
drop function public.list_my_connections(integer, integer);
drop function public.list_my_network_notifications(integer);
drop function public.mark_my_network_notifications_read(uuid[]);
drop function public.network_connection_suspended();
drop function public.network_request_left(uuid, timestamptz);
drop function public.network_request_match(uuid, uuid, uuid);
drop function public.network_request_status(public.network_connection_request, uuid);
drop function public.network_request_card(uuid, uuid, text);
drop function public.network_request_send_core(uuid, uuid, uuid, uuid);
drop function public.network_request_accept_core(uuid, uuid);
drop function public.network_request_purge();
drop table public.network_notification;
drop table public.network_connection;
drop table public.network_connection_request;

commit;
