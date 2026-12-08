/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5420 - CI-02B-1: leitura enriquecida dos exemplares para o painel "Preparar cartas para troca"
Versão......: 1.0 (2026-12-08, CI-02B-1, rodada A — PROPOSTA, NÃO EXECUTADA)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor STD-005 (CI02B1_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5420 → POST (gate).
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md §20 (CI-02B); 5419 (CI-02A).
Objetivo....: identificar, para a interface, os exemplares FÍSICOS que a 5419 já listou (candidatos, classificados,
              estados, avisos): nome, Set, número, imagem, variante, idioma e condição de cada exemplar.
Princípio...: a 5419 continua sendo a ÚNICA fonte de elegibilidade, estratégias, classificação e paginação. Esta
              função NÃO decide quem é candidato nem lê a classificação: recebe ids de exemplares (até 500, a
              página que a 5419 devolveu) e devolve a identificação de cada um que pertence ao titular. Uma linha
              por exemplar (a identidade física é preservada); o agrupamento por carta é da interface (chave
              canônica variante + idioma, a mesma da 5419 e de "Cartas repetidas").
Uso.........: get_my_trade_candidates / get_my_trade_classified / get_my_trade_revocations (5419, paginadas por
              chave) → ids da página → get_my_trade_copy_details(ids). 5.000 exemplares = ~10 + ~10 chamadas.
Contrato....:
  get_my_trade_copy_details(p_physical_card_ids uuid[]) → uma linha por exemplar do titular, ordenada por id:
    physical_card_id, card_id, card_name, collector_number, collector_total,
    card_set_code, card_set_name, card_set_release_date, card_set_release_order, collector_order,
    card_variant_id, variant_label (acabamento · tiragem · contexto, como 5163), is_default_variant,
    language_code, condition_code, image_path_pt, image_path_en (frente primária ativa, como 4032)
Privacidade.: SECURITY DEFINER, search_path vazio, auth.uid() obrigatório; só exemplares do inventário do próprio
              titular — id alheio ou inexistente simplesmente não aparece (sem erro que revele existência).
              Nenhum dado de outro colecionador; não lê localização, coleção, fichário, preço nem Rede.
Erros.......: 28000 NOT_AUTHENTICATED; 22023 INVALID_BATCH (nulo, vazio, com nulo, não unidimensional) |
              BATCH_TOO_LARGE (> 500).
Não altera..: nenhuma tabela, nenhum dado, nenhuma função existente (5419 intacta: conferido pelo PRE/POST).
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regprocedure('public.get_my_trade_copy_details(uuid[])') is not null
     or exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.proname = 'get_my_trade_copy_details') then
    raise exception 'PRECHECK 5420: get_my_trade_copy_details já existe';
  end if;
  if to_regprocedure('public.get_my_trade_candidates(text, uuid, integer)') is null
     or to_regclass('public.trade_availability') is null then
    raise exception 'PRECHECK 5420: 5419 ausente';
  end if;
  if to_regclass('public.card_printing_profile') is null or to_regclass('public.card_edition_context_profile') is null
     or to_regclass('public.card_asset') is null or to_regclass('public.card_asset_type') is null then
    raise exception 'PRECHECK 5420: tabelas de catálogo ausentes';
  end if;
end
$pre$;

create function public.get_my_trade_copy_details(p_physical_card_ids uuid[])
returns table (
  physical_card_id       uuid,
  card_id                uuid,
  card_name              text,
  collector_number       text,
  collector_total        integer,
  card_set_code          text,
  card_set_name          text,
  card_set_release_date  date,
  card_set_release_order integer,
  collector_order        integer,
  card_variant_id        uuid,
  variant_label          text,
  is_default_variant     boolean,
  language_code          text,
  condition_code         text,
  image_path_pt          text,
  image_path_en          text
)
language plpgsql
security definer
stable
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_inv uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_physical_card_ids is null or cardinality(p_physical_card_ids) = 0
     or array_ndims(p_physical_card_ids) <> 1 or array_position(p_physical_card_ids, null) is not null then
    raise exception 'INVALID_BATCH' using errcode = '22023';
  end if;
  if cardinality(p_physical_card_ids) > 500 then
    raise exception 'BATCH_TOO_LARGE' using errcode = '22023';
  end if;
  select i.id into v_inv from public.inventory i where i.owner_user_id = v_uid;

  return query
  with mine as (
    select pc.id, pc.card_variant_id, pc.language_id, pc.condition_code
      from public.physical_card pc
     where pc.id = any (p_physical_card_ids) and pc.inventory_id = v_inv
  ), front as (
    select ca.card_id,
           max(ca.storage_path) filter (where l.code = 'pt-BR') as path_pt,
           max(ca.storage_path) filter (where l.code = 'en') as path_en
      from public.card_asset ca
      join public.card_asset_type cat on cat.id = ca.asset_type_id
      join public.language l on l.id = ca.language_id
     where cat.code = 'CARD_FRONT' and ca.is_primary and ca.is_active
       and ca.card_id in (select v.card_id from mine m join public.card_variant v on v.id = m.card_variant_id)
     group by ca.card_id
  )
  select m.id, c.id, c.name::text, c.collector_number::text, c.collector_total,
         cs.code::text, cs.name::text, cs.release_date, cs.release_order, c.collector_order,
         cv.id, nullif(concat_ws(' · ', vt.name, pp.name, ec.name), '')::text, cv.is_default,
         lg.code::text, m.condition_code::text, f.path_pt::text, f.path_en::text
    from mine m
    join public.card_variant cv on cv.id = m.card_variant_id
    join public.card c on c.id = cv.card_id
    join public.card_set cs on cs.id = c.card_set_id
    join public.language lg on lg.id = m.language_id
    left join public.card_variant_type vt on vt.id = cv.variant_type_id
    left join public.card_printing_profile pp on pp.id = cv.printing_profile_id
    left join public.card_edition_context_profile ec on ec.id = cv.edition_context_profile_id
    left join front f on f.card_id = c.id
   order by m.id;
end
$fn$;

comment on function public.get_my_trade_copy_details(uuid[]) is
  'CI-02B-1 (5420): identificação dos exemplares do próprio titular (até 500 ids da página da 5419) — carta, Set, número, variante, idioma, condição e imagem; uma linha por exemplar. Não decide elegibilidade nem lê classificação (fonte: 5419). Exige auth.uid().';

revoke all on function public.get_my_trade_copy_details(uuid[]) from public, anon;
grant execute on function public.get_my_trade_copy_details(uuid[]) to authenticated;

do $chk$
begin
  if not exists (select 1 from pg_catalog.pg_proc q where q.oid = to_regprocedure('public.get_my_trade_copy_details(uuid[])')
                  and q.prosecdef and q.provolatile = 's' and q.proconfig @> array['search_path=""']
                  and has_function_privilege('authenticated', q.oid, 'EXECUTE')
                  and not has_function_privilege('anon', q.oid, 'EXECUTE')) then
    raise exception 'POSTCHECK 5420: função sem a forma esperada';
  end if;
  if coalesce(public.network_discovery_open(), true) then
    raise exception 'POSTCHECK 5420: descoberta da Rede aberta';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
