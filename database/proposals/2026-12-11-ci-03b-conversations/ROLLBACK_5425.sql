/*
ROLLBACK da 5425 — remove SÓ o que a 5425 criou: o agendamento da retenção, onze funções e as três tabelas privadas
(conversas, estados e mensagens, com os dados delas). Nada da 5409, 5422, 5423 ou 5424 muda.
Gerado por build_ci03b.py (não editar). Só com autorização expressa, pelo executor (CI03B_ROLLBACK_MANIFEST.txt).
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.network_conversation') is null or to_regclass('public.network_conversation_member') is null or to_regclass('public.network_message') is null
     or to_regprocedure('public.send_my_message(uuid, text, uuid)') is null then
    raise exception 'ROLLBACK 5425: 5425 ausente ou incompleta — nada a desfazer';
  end if;
end
$pre$;

select cron.unschedule('network-messages-daily-purge');

drop function public.send_my_message(uuid, text, uuid);
drop function public.list_my_conversations(integer, integer);
drop function public.list_my_messages(uuid, timestamptz, integer);
drop function public.mark_my_conversation_read(uuid);
drop function public.hide_my_conversation(uuid);
drop function public.list_my_message_notifications(integer);
drop function public.mark_my_message_notifications_read(uuid[]);
drop function public.network_conversations_open();
drop function public.network_conversation_view(uuid, uuid, uuid);
drop function public.network_message_send_core(uuid, uuid, text, uuid);
drop function public.network_message_purge();
drop table public.network_message;
drop table public.network_conversation_member;
drop table public.network_conversation;

commit;
