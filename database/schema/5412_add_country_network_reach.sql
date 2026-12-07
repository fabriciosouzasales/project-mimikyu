/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5412 - Alcance "Todo o Brasil" (COUNTRY) na participação da Rede
Versão......: 1.0 (2026-12-07, CI-01B-3a, rodada A — PROPOSTA, NÃO EXECUTADA)
Contrato....: CI-01 §15.1 D-03 (emenda: COUNTRY é o maior alcance; ordem bairro < cidade < região < estado <
              Brasil; entre dois participantes vale o menor — regra aplicada só no CI-04).
Escopo......: (1) amplia a restrição chk_network_participation_reach com 'COUNTRY'; (2) recria save_my_network_profile com o
              MESMO corpo da 5409, mudando só a lista de alcances aceitos (gerado pelo build_ci01b3a.py a partir
              de database/schema/5409). CREATE OR REPLACE preserva dono e permissões. Nada mais muda:
              network_effective_reach só trata o bairro; descoberta segue fechada; nenhum perfil é alterado.
Execução....: executor STD-005, manifesto CI01B3A_MANIFEST.txt (PRE → 5412 → POST).
================================================================
*/

begin;

set local lock_timeout = '5s';

-- (1) restrição: um único ALTER (sem janela sem restrição). Linhas existentes continuam válidas.
alter table public.network_participation
  drop constraint chk_network_participation_reach,
  add constraint chk_network_participation_reach check (reach in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE', 'COUNTRY'));

-- (2) validação do titular: mesmo corpo da 5409, com 'COUNTRY' na lista aceita.
create or replace function public.save_my_network_profile(p_nickname text, p_reach text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid   uuid := auth.uid();
  v_issue text;
  v_nick  text;
  v_key   text;
  r       public.network_participation%rowtype;
  v_con   text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  v_issue := public.network_nickname_issue(p_nickname);
  if v_issue is not null then
    raise exception '%', v_issue using errcode = '22023';
  end if;
  if p_reach is null or p_reach not in ('NEIGHBORHOOD', 'CITY', 'REGION', 'STATE', 'COUNTRY') then
    raise exception 'INVALID_REACH' using errcode = '22023';
  end if;
  v_nick := public.network_nickname_normalize(p_nickname);
  v_key := public.network_nickname_key(v_nick);

  -- Aviso antecipado: apelido já em uso por participação ativa ou pausada de outra pessoa. A garantia
  -- definitiva é o índice único (só ACTIVE/PAUSED), conferido de novo na ativação.
  if exists (select 1 from public.network_participation o
              where o.nickname_key = v_key and o.status in ('ACTIVE', 'PAUSED') and o.user_id <> v_uid) then
    raise exception 'NICKNAME_TAKEN' using errcode = '22023';
  end if;

  begin
    select * into r from public.network_participation p where p.user_id = v_uid for update;
    if not found then
      insert into public.network_participation (user_id, status, nickname, nickname_key, reach)
      values (v_uid, 'PREPARING', v_nick, v_key, p_reach);
    elsif r.status = 'LEFT' then
      update public.network_participation p
         set status = 'PREPARING', nickname = v_nick, nickname_key = v_key, reach = p_reach,
             nickname_changed_at = null, activated_at = null, paused_at = null, updated_at = now()
       where p.user_id = v_uid;
    else
      if v_key <> r.nickname_key and r.status in ('ACTIVE', 'PAUSED')
         and r.nickname_changed_at is not null and r.nickname_changed_at > now() - interval '30 days' then
        raise exception 'NICKNAME_CHANGE_TOO_SOON' using errcode = '55000';
      end if;
      update public.network_participation p
         set nickname = v_nick, nickname_key = v_key, reach = p_reach,
             nickname_changed_at = case when v_key <> r.nickname_key and r.status in ('ACTIVE', 'PAUSED')
                                        then now() else p.nickname_changed_at end,
             updated_at = now()
       where p.user_id = v_uid
         and (p.nickname, p.reach) is distinct from (v_nick, p_reach);
    end if;
  exception when unique_violation then
    get stacked diagnostics v_con = constraint_name;
    if v_con = 'uq_network_participation_nickname_key' then
      raise exception 'NICKNAME_TAKEN' using errcode = '22023';
    end if;
    raise;
  end;

  return public.network_status_for(v_uid);
end
$fn$;

commit;
