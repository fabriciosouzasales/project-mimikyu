/*
ROLLBACK da 5426 — SÓ PARA A JANELA SEM DADOS: admissível apenas enquanto não existe nenhum bloqueio (ativo ou desfeito
retido), nenhuma marca de conversa e nenhuma conexão encerrada por bloqueio (CI-03c-1-AUDIT-CORRECTION-01). Com dados,
RECUSA e nada muda: a recuperação passa a ser por correção progressiva (nova migration), nunca por rollback, porque
restaurar os corpos homologados e apagar as tabelas removeria restrições de interação e de leitura em vigor.
Na janela sem dados: restaura os três corpos HOMOLOGADOS substituídos (cópias canônicas 5422/5424/5425, byte a byte),
remove o agendamento, as seis funções novas e as duas tabelas privadas (vazias).
Gerado por build_ci03c1.py (não editar). Só com autorização expressa (CI03C1_ROLLBACK_MANIFEST.txt, depois da guarda).
*/
begin;

set local lock_timeout = '5s';

-- Trava antes de conferir: nenhum bloqueio novo entra entre a conferência e as remoções.
lock table public.network_block, public.network_conversation_block, public.network_connection in share row exclusive mode;

do $pre$
begin
  if to_regclass('public.network_block') is null or to_regclass('public.network_conversation_block') is null
     or to_regprocedure('public.block_my_collector(text, uuid, uuid)') is null then
    raise exception 'ROLLBACK 5426: 5426 ausente ou incompleta — nada a desfazer';
  end if;
  -- Proteção dos usuários: com qualquer dado de bloqueio, o rollback destrutivo é RECUSADO.
  if not (not exists (select 1 from public.network_block) and not exists (select 1 from public.network_conversation_block) and not exists (select 1 from public.network_connection n where n.end_reason = 'BLOCKED')) then
    raise exception 'ROLLBACK 5426 RECUSADO: existem bloqueios, marcas ou conexões encerradas por bloqueio — usar correção progressiva (nova migration)';
  end if;
end
$pre$;

select cron.unschedule('network-blocks-daily-purge');

create or replace function public.network_opportunity_blocked(p_a uuid, p_b uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select false
$fn$;

create or replace function public.network_request_status(r public.network_connection_request, p_viewer uuid)
returns text
language sql
stable
set search_path = ''
as $fn$
  select case
    when p_viewer = r.requester_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id) then 'UNAVAILABLE'
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status = 'CANCELLED' or r.entry_id is null then 'CANCELLED'
        when r.status = 'UNAVAILABLE' or public.network_request_left(r.recipient_id, r.created_at) then 'UNAVAILABLE'
        when pg_catalog.clock_timestamp() < r.expires_at then 'AWAITING'
        else 'NO_RESPONSE'
      end
    when p_viewer = r.recipient_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id) then null
        when public.network_request_left(r.requester_id, r.created_at) then null
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status in ('CANCELLED', 'UNAVAILABLE') or r.entry_id is null then null
        when r.status = 'REFUSED' then 'REFUSED'
        when pg_catalog.clock_timestamp() >= r.expires_at then 'EXPIRED'
        when exists (select 1 from public.network_participation p
                      where p.user_id = r.requester_id and p.status = 'PAUSED') then null
        else 'PENDING'
      end
  end
$fn$;

create or replace function public.network_conversation_view(p_connection_id uuid, p_conversation_id uuid, p_viewer uuid)
returns table (conv_state text, readable boolean, sendable boolean, other_id uuid, conversation_id uuid,
               connection_id uuid, o_ended_at timestamptz, viewer_side text)
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  c        public.network_connection%rowtype;
  v        public.network_conversation%rowtype;
  v_low    uuid;
  v_high   uuid;
  v_other  uuid;
  v_side   text;
  v_since  timestamptz;
  v_end    timestamptz;
  v_by_oth boolean;
  v_by_me  boolean;
  v_left_o boolean;
  v_left_m boolean;
begin
  if p_viewer is null or (p_connection_id is null and p_conversation_id is null) then
    return;
  end if;
  if p_conversation_id is not null then
    select * into v from public.network_conversation x where x.id = p_conversation_id;
    if v.connection_id is not null then
      select * into c from public.network_connection n where n.id = v.connection_id;
    end if;
  else
    select * into c from public.network_connection n where n.id = p_connection_id;
    -- A chave pública é o id da conexão (5424); continua válida depois que a conexão é apagada.
    select * into v from public.network_conversation x where x.connection_key = p_connection_id;
  end if;
  if c.id is null and v.id is null then
    return;
  end if;
  -- Lados da conversa. Conta excluída: o lado do titular é null (anonimizado) — o outro continua participante.
  v_low := coalesce(c.user_low, v.user_low);
  v_high := coalesce(c.user_high, v.user_high);
  if p_viewer is distinct from v_low and p_viewer is distinct from v_high then
    return;
  end if;
  v_side := case when p_viewer = v_low then 'LOW' else 'HIGH' end;
  v_other := case when v_side = 'LOW' then v_high else v_low end;
  conversation_id := v.id;
  connection_id := coalesce(c.id, v.connection_key);
  other_id := v_other;
  viewer_side := v_side;
  if v_other is null then
    -- Conta do outro participante excluída: encerrada, sem envio; leitura por 30 dias para quem fica.
    v_end := coalesce(v.closed_at, c.ended_at, pg_catalog.clock_timestamp());
    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;
    o_ended_at := v_end;
    return next;
    return;
  end if;
  v_since := coalesce(c.created_at, v.created_at);
  v_by_oth := public.network_opportunity_blocked(v_other, p_viewer);
  v_by_me := public.network_opportunity_blocked(p_viewer, v_other);
  v_left_o := public.network_request_left(v_other, v_since);
  v_left_m := public.network_request_left(p_viewer, v_since);
  v_end := coalesce(v.closed_at, c.ended_at,
                    (select p.left_at from public.network_participation p
                      where p.user_id = v_other and p.left_at is not null and p.left_at >= v_since),
                    pg_catalog.clock_timestamp());

  if v_by_oth or v_left_m then
    conv_state := 'CLOSED'; readable := false; sendable := false; o_ended_at := v_end;
  elsif c.id is null or c.ended_at is not null or v.closed_at is not null or v_left_o or v_by_me then
    conv_state := 'CLOSED'; readable := v_end > pg_catalog.clock_timestamp() - interval '30 days'; sendable := false;
    o_ended_at := v_end;
  elsif exists (select 1 from public.network_participation p where p.user_id in (v_low, v_high) and p.status = 'PAUSED') then
    conv_state := 'PAUSED'; readable := true; sendable := false; o_ended_at := null;
  elsif public.network_status_for(p_viewer) ->> 'status' is distinct from 'ACTIVE'
        or public.network_status_for(v_other) ->> 'status' is distinct from 'ACTIVE' then
    conv_state := 'UNAVAILABLE'; readable := true; sendable := false; o_ended_at := null;
  else
    conv_state := 'ACTIVE'; readable := true; sendable := true; o_ended_at := null;
  end if;
  return next;
end
$fn$;

drop function public.block_my_collector(text, uuid, uuid);
drop function public.unblock_my_collector(uuid);
drop function public.list_my_blocked_collectors(integer, integer);
drop function public.network_block_core(uuid, uuid, uuid);
drop function public.network_unblock_core(uuid, uuid);
drop function public.network_block_purge();
drop table public.network_conversation_block;
drop table public.network_block;

commit;
