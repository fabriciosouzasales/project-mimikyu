#!/usr/bin/env python3
"""Pokédex P8-B — "O que falta, por situação": leituras 5399 (resumo) e 5400 (lista paginada).

Rodada A (STD-005): gera as migrations, PRE/POST somente leitura, reversões, o harness 5898 e os
manifestos do executor v1.4. NADA aqui é executado; nenhum arquivo é migration aplicada.

Regras canônicas reaproveitadas (não alteradas):
- universo/escopo: o mesmo da 5204/5211 (posições da Pokédex da coleção, por gerações do escopo);
- conquista: posição com >= 1 vínculo de carta desta coleção (5102/5103/5204);
- situação, na precedência da 5204: OWNED → AVAILABLE (cópia LIVRE com a espécie principal) →
  ELSEWHERE (cópias só em OUTRAS coleções) → NOT_FOUND;
- "pronto" = a regra da 5211 (carta Pokémon, espécie principal, sem coleção).
"""
import hashlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
PKG = "database\\proposals\\2026-11-29-p8-b-missing-by-situation"

# md5 do prosrc no LIVE (conferidos em 2026-11-29, consulta somente leitura) — dependências semânticas.
MD5_5204 = "79d2cd331031b5c98c64f2c43ecb077f"  # get_my_pokedex_positions — precedência e universo
MD5_5211 = "2bdd2a7513f91f0055c4609ba3113aa4"  # get_my_pokedex_bulk_link_preview — regra do "pronto"
SIG_5204 = "public.get_my_pokedex_positions(uuid, text, text, integer, integer)"
SIG_5211 = "public.get_my_pokedex_bulk_link_preview(uuid, text)"
SIG_5399 = "public.get_my_pokedex_missing_summary(uuid)"
SIG_5400 = "public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)"

# ---------------------------------------------------------------------------------------------
# Trechos comuns aos dois corpos — o static check exige que sejam IDÊNTICOS nas duas funções.
# ---------------------------------------------------------------------------------------------
AUTH = """  if v_user is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
"""

BOUNDARY = """  -- Fronteira de autorização antes de qualquer tabela de acervo/catálogo — a mesma da 5211:
  -- coleção Pokédex ATIVA do titular. Alheia, inexistente, arquivada ou não Pokédex → zero linhas.
  select cr.id, cpr.pokedex_id, cpr.scope_kind into v_ref, v_dex, v_scope
  from public.collection c
  join public.collection_reference cr
    on cr.collection_id = c.id and cr.reference_kind = 'POKEDEX'
  join public.collection_pokedex_reference cpr
    on cpr.collection_reference_id = cr.id
  where c.id = p_collection_id
    and c.owner_user_id = v_user
    and c.lifecycle_status = 'ACTIVE'
    and c.mode = 'REFERENCE_BASED'
    and c.completion_policy = 'REFERENCE_POSITION';

  if v_ref is null then
    return;
  end if;

  select i.id into v_inventory
  from public.inventory i
  where i.owner_user_id = v_user;
"""

MINE = """  mine as materialized (
    -- Exemplares do acervo do titular, lidos UMA vez (a partir do inventário, nunca do catálogo).
    select pc.id as pc_id, cv.card_id, (cc.code = 'POKEMON') as is_pkmn,
           cps.pokemon_species_id as sp_id, ca.id as alloc_id, ca.collection_id as coll_id,
           (ca.id is not null and exists (select 1 from public.collection_pokedex_position_assignment a2
                                          where a2.collection_allocation_id = ca.id)) as is_linked
    from public.physical_card pc
    join public.card_variant cv  on cv.id = pc.card_variant_id
    join public.card c           on c.id = cv.card_id
    join public.card_category cc on cc.id = c.category_id
    left join public.card_primary_species cps on cps.card_id = c.id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
    where pc.inventory_id = v_inventory
  ),"""

LINKED = """  linked as (
    -- Conquista (5102/5103/5204): posição com >= 1 vínculo de carta DESTA coleção.
    select distinct a.pokedex_position_id as pos_id
    from public.collection_allocation ca
    join public.collection_pokedex_position_assignment a on a.collection_allocation_id = ca.id
    where ca.collection_id = p_collection_id
  ),"""

INV = """  inv as (
    -- Mesmas contagens da 5204 (livres; em outras coleções). held_n: cópias da espécie NESTA coleção
    -- sem vínculo — informativo, fora da precedência (não muda a situação, D5).
    select m.sp_id,
           count(*) filter (where m.alloc_id is null) as free_n,
           count(*) filter (where m.alloc_id is not null and m.coll_id <> p_collection_id) as other_n,
           count(*) filter (where m.coll_id = p_collection_id and not m.is_linked) as held_n
    from mine m
    where m.is_pkmn and m.sp_id is not null
    group by m.sp_id
  ),"""

PRECEDENCE = """           case when l.pos_id is not null then 'OWNED'
                when coalesce(iv.free_n, 0) > 0 then 'AVAILABLE'
                when coalesce(iv.other_n, 0) > 0 then 'ELSEWHERE'
                else 'NOT_FOUND' end as st,"""

SCOPE_WHERE = """    where pp.pokedex_id = v_dex
      and (v_scope = 'FULL_REFERENCE'
           or exists (select 1 from public.collection_pokedex_scope_generation sg
                      where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))"""

DECLARE = """#variable_conflict use_column
declare
  v_user      uuid := (select auth.uid());
  v_ref       uuid;
  v_dex       uuid;
  v_scope     text;
  v_inventory uuid;
"""

BODY_5399 = f"""
{DECLARE}begin
{AUTH}
{BOUNDARY}
  return query
  with
{MINE}
  scope as (
    select pp.id as pos_id, s.id as sp_id, g.code::text as gcode, g.ordinal_number::integer as gord
    from public.pokedex_position pp
    join public.pokemon_species s    on s.id = pp.species_id
    join public.pokemon_generation g on g.id = s.generation_id
{SCOPE_WHERE}
  ),
{LINKED}
{INV}
  classified as (
    select sc.gcode, sc.gord,
{PRECEDENCE}
           (l.pos_id is null and coalesce(iv.held_n, 0) > 0) as held
    from scope sc
    left join linked l on l.pos_id = sc.pos_id
    left join inv iv   on iv.sp_id = sc.sp_id
  ),
  unidentified as (
    -- D4: exemplares de cartas Pokémon SEM espécie principal, fora desta coleção. Não entram em
    -- nenhuma situação; contados em exemplares e em cartas distintas. Nada é inferido.
    select count(*)::integer as copies, count(distinct m.card_id)::integer as cards
    from mine m
    where m.is_pkmn and m.sp_id is null and m.coll_id is distinct from p_collection_id
  )
  -- N3: uma linha por geração (row_kind = 'GENERATION') e UMA linha de escopo (row_kind = 'SCOPE',
  -- generation_code nulo) com os totais. As contagens de cartas sem espécie (D4) são globais ao
  -- acervo: só existem na linha SCOPE (nulas nas linhas de geração) e nunca devem ser somadas.
  select case when grouping(k.gcode) = 1 then 'SCOPE' else 'GENERATION' end,
         k.gcode, k.gord,
         count(*)::integer,
         count(*) filter (where k.st = 'OWNED')::integer,
         count(*) filter (where k.st <> 'OWNED')::integer,
         count(*) filter (where k.st = 'AVAILABLE')::integer,
         count(*) filter (where k.st = 'ELSEWHERE')::integer,
         count(*) filter (where k.st = 'NOT_FOUND')::integer,
         count(*) filter (where k.held)::integer,
         case when grouping(k.gcode) = 1 then (select u.copies from unidentified u) end,
         case when grouping(k.gcode) = 1 then (select u.cards from unidentified u) end
  from classified k
  group by grouping sets ((k.gcode, k.gord), ())
  order by grouping(k.gcode), k.gord, k.gcode;
end;
"""

BODY_5400 = f"""
{DECLARE}  v_situation text := upper(btrim(coalesce(p_situation, '')));
begin
{AUTH}
  -- Só as três situações de pendência (D2). OWNED não é pendência.
  if v_situation not in ('AVAILABLE', 'ELSEWHERE', 'NOT_FOUND') then
    raise exception 'INVALID_SITUATION' using errcode = '22023';
  end if;

  if p_limit is null or p_limit < 1 or p_limit > 500
     or p_offset is null or p_offset < 0 or p_offset > 2000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;

{BOUNDARY}
  return query
  with
{MINE}
  scope as (
    select pp.id as pos_id, pp.position_number as pnum, s.id as sp_id, s.canonical_name::text as sp_name,
           g.code::text as gcode, g.ordinal_number::integer as gord
    from public.pokedex_position pp
    join public.pokemon_species s    on s.id = pp.species_id
    join public.pokemon_generation g on g.id = s.generation_id
{SCOPE_WHERE}
      and (p_generation_code is null or g.code = p_generation_code)
  ),
{LINKED}
{INV}
  classified as (
    select sc.pos_id, sc.pnum, sc.sp_id, sc.sp_name, sc.gcode, sc.gord,
{PRECEDENCE}
           coalesce(iv.free_n, 0)::integer as free_n,
           coalesce(iv.other_n, 0)::integer as other_n,
           coalesce(iv.held_n, 0) > 0 as held
    from scope sc
    left join linked l on l.pos_id = sc.pos_id
    left join inv iv   on iv.sp_id = sc.sp_id
  ),
  page as (
    select k.*, count(*) over () as total
    from classified k
    where k.st = v_situation
    order by k.pnum, k.pos_id
    limit p_limit offset p_offset
  )
  select p.pos_id, p.pnum, p.sp_id, p.sp_name, p.gcode, p.gord,
         art.path,
         p.st, p.free_n, p.other_n, p.held,
         coalesce(oc.names, '{{}}'::text[]), coalesce(oc.archived, '{{}}'::boolean[]),
         coalesce(oc.n, 0), coalesce(oc.n_archived, 0),
         p.total
  from page p
  left join lateral (
    select w.display_storage_path::text as path
    from public.pokemon_species_artwork w
    where w.pokemon_species_id = p.sp_id
      and w.status = 'IMPORTED'
      and w.display_storage_path is not null
    order by w.created_at, w.id
    limit 1
  ) art on true
  left join lateral (
    -- D3/D6: OUTRAS coleções do titular com carta reconhecida da espécie — distintas; até 3 nomes,
    -- ativas antes de arquivadas, depois por nome e id. names[i] e archived[i] vêm da MESMA ordem
    -- (alinhados). n = total de coleções; n_archived = quantas delas estão arquivadas (inclusive as
    -- além das 3 exibidas). Só para ELSEWHERE: a condição fica DENTRO do subquery (N1), então o
    -- acervo não é varrido para as outras situações. Sem ids, sem movimentação.
    select (array_agg(d.name     order by d.archived, d.name, d.id))[1:3] as names,
           (array_agg(d.archived order by d.archived, d.name, d.id))[1:3] as archived,
           count(*)::integer as n,
           count(*) filter (where d.archived)::integer as n_archived
    from (select distinct col.id, col.name::text as name, (col.lifecycle_status = 'ARCHIVED') as archived
          from mine m
          join public.collection col on col.id = m.coll_id
          where p.st = 'ELSEWHERE'
            and m.is_pkmn and m.sp_id = p.sp_id
            and m.coll_id <> p_collection_id
            and col.owner_user_id = v_user) d
  ) oc on true
  order by p.pnum, p.pos_id;
end;
"""

MD5_5399 = hashlib.md5(BODY_5399.encode()).hexdigest()
MD5_5400 = hashlib.md5(BODY_5400.encode()).hexdigest()


def proc(sig):
    return f"to_regprocedure('{sig}')"


def md5_of(sig):
    return f"(select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = {proc(sig)})"


DEPS_OK = f"{md5_of(SIG_5204)} = '{MD5_5204}' and {md5_of(SIG_5211)} = '{MD5_5211}'"
DEPS_MD5 = f"md5(coalesce({md5_of(SIG_5204)}, '') || coalesce({md5_of(SIG_5211)}, ''))"
CATEGORY_INVARIANT = ("exists (select 1 from pg_catalog.pg_trigger t where t.tgrelid = to_regclass('public.card_primary_species') "
                      "and t.tgname = 'trg_010_enforce_card_primary_species_category' and not t.tgisinternal)")


def postcheck(sig, md5):
    return f"""  f := {proc(sig)};
  if f is null
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = f) is distinct from '{md5}'
     or (select p.prosecdef from pg_catalog.pg_proc p where p.oid = f) is not true
     or (select p.provolatile from pg_catalog.pg_proc p where p.oid = f) is distinct from 's'
     or not (array['search_path=""'::text] <@ coalesce((select p.proconfig from pg_catalog.pg_proc p where p.oid = f), array[]::text[]))
     or pg_catalog.has_function_privilege('authenticated', f, 'EXECUTE') is not true
     or pg_catalog.has_function_privilege('anon', f, 'EXECUTE') is not false
     or pg_catalog.has_function_privilege('service_role', f, 'EXECUTE') is not false
     or exists (select 1 from pg_catalog.pg_proc p cross join lateral pg_catalog.aclexplode(p.proacl) a where p.oid = f and a.grantee = 0) then
    raise exception 'POSTCHECK P8-B: {sig} fora do estado esperado';
  end if;"""


RET_5399 = """  row_kind            text,
  generation_code     text,
  generation_ordinal  integer,
  scope_total         integer,
  owned_count         integer,
  missing_count       integer,
  available_count     integer,
  elsewhere_count     integer,
  not_found_count     integer,
  held_unlinked_count integer,
  unidentified_copies integer,
  unidentified_cards  integer"""

RET_5400 = """  pokedex_position_id           uuid,
  position_number               integer,
  species_id                    uuid,
  species_name                  text,
  generation_code               text,
  generation_ordinal            integer,
  species_artwork_path          text,
  situation                     text,
  copies_available              integer,
  copies_elsewhere              integer,
  held_unlinked                 boolean,
  elsewhere_collection_names    text[],
  elsewhere_collection_archived boolean[],
  elsewhere_collection_count    integer,
  elsewhere_archived_count      integer,
  total_count                   bigint"""

COMMENT_5399 = ("Pokédex P8-B (5399): resumo da coleção Pokédex ATIVA do titular — uma linha GENERATION por geração do escopo "
                "e uma linha SCOPE (generation_code nulo) com os totais. Faltantes por situação AVAILABLE/ELSEWHERE/NOT_FOUND "
                "(precedência da 5204; pronto = regra da 5211); soma = missing_count. held_unlinked_count (D5) fora da soma. "
                "unidentified_* (D4) são globais ao acervo e só aparecem na linha SCOPE.")
COMMENT_5400 = ("Pokédex P8-B (5400): Pokémon que faltam de UMA situação (AVAILABLE/ELSEWHERE/NOT_FOUND), geração opcional do "
                "escopo, ordem nacional, paginado no banco (1..500, offset <= 2000). ELSEWHERE: até 3 nomes das outras coleções do "
                "titular (ativas antes de arquivadas) com o indicador de arquivada alinhado, o total de coleções e quantas são "
                "arquivadas. Nunca devolve ids de acervo.")

MIGRATION_NAME = "5399_5400_create_pokedex_missing_by_situation_reads.sql"

MIGRATION = f"""/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5399 + 5400 - Leituras da P8-B "O que falta, por situação" (migration única, transacional)
Versão......: 1.1 (2026-11-29, P8-B consolidação final; 1.0: rodada A, duas migrations)
Status......: PROPOSTA — NÃO EXECUTADA. Execução só pelo executor por arquivo (P8B_MANIFEST.txt), com
              PRE aprovado e autorização expressa do proprietário.
Cria........: 5399 public.get_my_pokedex_missing_summary(uuid)
              5400 public.get_my_pokedex_missing_positions(uuid, text, text, integer, integer)
Natureza....: LEITURAS novas e aditivas (SECURITY DEFINER, STABLE, search_path vazio, EXECUTE só
              authenticated). Não altera 5204, 5211, 5201, 5102 nem qualquer contrato existente.
Atomicidade.: as duas funções entram juntas ou nenhuma (uma transação).
Reversão....: ROLLBACK_5399_5400.sql (DROP só das duas funções novas, conferidas por md5).
Contrato....: README.md do pacote.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if {proc(SIG_5399)} is not null or {proc(SIG_5400)} is not null then
    raise exception 'PRECHECK P8-B: JÁ APLICADA ou ESTADO DIVERGENTE';
  end if;
  if not ({DEPS_OK}) then
    raise exception 'PRECHECK P8-B: 5204/5211 diferem do canônico — a regra replicada não vale mais';
  end if;
  if not ({CATEGORY_INVARIANT}) then
    raise exception 'PRECHECK P8-B: invariante de categoria da espécie principal ausente';
  end if;
end;
$pre$;

-- 5399 ---------------------------------------------------------------------------------------
create function public.get_my_pokedex_missing_summary(
  p_collection_id uuid
)
returns table (
{RET_5399}
)
language plpgsql
stable
security definer
set search_path = ''
as $fn${BODY_5399}$fn$;

comment on function {SIG_5399} is
  '{COMMENT_5399}';

revoke all on function {SIG_5399} from public, anon, service_role;
grant execute on function {SIG_5399} to authenticated;

-- 5400 ---------------------------------------------------------------------------------------
create function public.get_my_pokedex_missing_positions(
  p_collection_id   uuid,
  p_situation       text,
  p_generation_code text    default null,
  p_limit           integer default 60,
  p_offset          integer default 0
)
returns table (
{RET_5400}
)
language plpgsql
stable
security definer
set search_path = ''
as $fn${BODY_5400}$fn$;

comment on function {SIG_5400} is
  '{COMMENT_5400}';

revoke all on function {SIG_5400} from public, anon, service_role;
grant execute on function {SIG_5400} to authenticated;

do $post$
declare
  f oid;
begin
{postcheck(SIG_5399, MD5_5399)}
{postcheck(SIG_5400, MD5_5400)}
  if not ({DEPS_OK}) then
    raise exception 'POSTCHECK P8-B: 5204/5211 alteradas';
  end if;
end;
$post$;

commit;
"""

SELECT_HEAD = "select jsonb_build_object(\n  'executor',                    current_user,\n"

PRE = f"""/*
Pokédex P8-B — 5399+5400: PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true.
Sem chave de barreira: as leituras novas não dependem da barreira 5389 (V1-13).
*/

{SELECT_HEAD}  'ausentes_5399_5400',          {proc(SIG_5399)} is null and {proc(SIG_5400)} is null,
  'dependencias_canonicas',      {DEPS_OK},
  'dependencias_md5',            {DEPS_MD5},
  'invariante_categoria',        {CATEGORY_INVARIANT},
  'pode_criar_em_public',        pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as p8b_pre;
"""


def post_fn(sig, md5, key):
    return (f"  '{key}_md5_ok',               {md5_of(sig)} = '{md5}',\n"
            f"  '{key}_definer_estavel',      (select p.prosecdef and p.provolatile = 's' and array['search_path=\"\"'::text] <@ coalesce(p.proconfig, array[]::text[])\n"
            f"                                 from pg_catalog.pg_proc p where p.oid = {proc(sig)}),\n"
            f"  '{key}_so_authenticated',     pg_catalog.has_function_privilege('authenticated', {proc(sig)}, 'EXECUTE')\n"
            f"                                and not pg_catalog.has_function_privilege('anon', {proc(sig)}, 'EXECUTE')\n"
            f"                                and not pg_catalog.has_function_privilege('service_role', {proc(sig)}, 'EXECUTE'),\n")


POST = f"""/*
Pokédex P8-B — 5399+5400: POST SOMENTE LEITURA (um SELECT, modo gate). PASS = booleanos true e
dependencias_md5 igual ao do PRE (5204/5211 intocadas).
*/

{SELECT_HEAD}{post_fn(SIG_5399, MD5_5399, 'funcao_5399')}{post_fn(SIG_5400, MD5_5400, 'funcao_5400')}  'dependencias_canonicas',      {DEPS_OK},
  'dependencias_md5',            {DEPS_MD5}
) as p8b_post;
"""

ROLLBACK = f"""/*
================================================================
Projeto.....: Project Mimikyu
Query.......: R5399+R5400 - Reversão da migration única da P8-B (remove só as duas leituras novas)
Status......: PROPOSTA — NÃO EXECUTADA. Só com autorização específica e com a migration confirmada.
Efeito......: a P8-B deixa de ter dados (a P8-A, a P7 e a Collection não dependem destas funções).
              Depois que a interface da P8-B for publicada, reverter tira a página do ar.
================================================================
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if {md5_of(SIG_5399)} is distinct from '{MD5_5399}'
     or {md5_of(SIG_5400)} is distinct from '{MD5_5400}' then
    raise exception 'PRECHECK R-P8-B: 5399/5400 ausentes ou divergentes';
  end if;
end;
$pre$;

drop function {SIG_5400};
drop function {SIG_5399};

do $post$
begin
  if {proc(SIG_5399)} is not null or {proc(SIG_5400)} is not null then
    raise exception 'POSTCHECK R-P8-B: função ainda existe';
  end if;
end;
$post$;

commit;
"""

FIVE = "select * from public.get_my_pokedex_missing_positions"

HARNESS = f"""/*
================================================================
Projeto.....: Project Mimikyu
Query.......: 5898 v1.3 - Validação funcional das leituras 5399/5400 (Pokédex P8-B)
Versão......: 1.3 (2026-11-29): dois IF com CASE passam a ter o CASE entre parênteses — o PL/pgSQL
              encerra a condição do IF no primeiro THEN, inclusive o de um CASE (erro 42601 da v1.2,
              run-20261129T233928Z). 1.2: só a moldura de canal muda. A Management API (`supabase db query
              --remote`, usada pelo executor) roda o texto inteiro numa transação IMPLÍCITA
              (e1e2/README.md §11, prova G2A-PROOF-01); BEGIN/ROLLBACK explícitos saíram. As
              verificações 0–14 da v1.1 são idênticas.
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (P8B_VALIDATION_MANIFEST.txt), com
              autorização expressa.
Natureza....: nada é gravado: o texto não tem nenhuma escrita, e a sentinela final SEMPRE aborta a
              transação implícita. Usa a identidade do titular da primeira coleção Pokédex ATIVA só
              como claim de sessão (precedente 6841) e uma identidade fictícia para o isolamento.
              Nenhum dado de usuário é impresso.
Fontes......: as igualdades usam fontes canônicas EXISTENTES e independentes das funções novas — R1
              (get_my_collection), 5211 (prévia do lote), 5204 (grade) — e, para D4/D5/D6, contagens
              diretas calculadas pelo dono do banco ANTES da troca de papel, com SQL próprio.
Igualdades..: `set transaction isolation level repeatable read` é a PRIMEIRA instrução: todas as
              leituras ocorrem no mesmo snapshot; uma divergência aqui é defeito, não concorrência.
Resultado...: PASS = o executor devolve exatamente o erro SQLSTATE P8BOK com a mensagem
              "5898 PASS" (sentinela final, só alcançada se todas as verificações anteriores
              passaram). Qualquer outro erro (5898 FAIL n, 28000, 22023, 42xxx...) = FAIL. Ausência
              de erro (sentinela não alcançada) = FAIL.
================================================================
*/

set transaction isolation level repeatable read;

-- 0. Alvo e expectativas independentes (como dono do banco, antes de trocar de papel).
select set_config('p8b.cid', coalesce((select c.id::text from public.collection c
                                       where c.completion_policy = 'REFERENCE_POSITION' and c.lifecycle_status = 'ACTIVE'
                                       order by c.created_at, c.id limit 1), ''), true) is not null as alvo;

do $$
declare
  v_cid   uuid := nullif(current_setting('p8b.cid'), '')::uuid;
  v_owner uuid;
  v_ref   uuid;
  v_t1    text;
  v_t2    text;
begin
  if v_cid is null then
    raise exception '5898 FAIL 0: nenhuma coleção Pokédex ativa para validar';
  end if;
  select c.owner_user_id into v_owner from public.collection c where c.id = v_cid;
  select cr.id into v_ref from public.collection_reference cr where cr.collection_id = v_cid and cr.reference_kind = 'POKEDEX';

  -- Outra coleção do titular que NÃO é Pokédex (para a recusa por tipo), se existir.
  perform set_config('p8b.other_cid', coalesce((select c.id::text from public.collection c
                                                where c.owner_user_id = v_owner and c.completion_policy <> 'REFERENCE_POSITION'
                                                order by c.created_at, c.id limit 1), ''), true);
  -- Uma geração catalogada FORA do escopo, se existir.
  perform set_config('p8b.gen_out', coalesce((select g.code::text from public.pokemon_generation g
                                              where not exists (select 1 from public.collection_pokedex_scope_generation sg
                                                                where sg.collection_reference_id = v_ref and sg.generation_id = g.id)
                                              order by g.ordinal_number limit 1), ''), true);

  -- D4 independente: exemplares (e cartas) Pokémon do titular sem espécie principal, fora desta coleção.
  perform set_config('p8b.d4_copies', (select count(*)::text
      from public.physical_card pc
      join public.inventory i on i.id = pc.inventory_id and i.owner_user_id = v_owner
      join public.card_variant cv on cv.id = pc.card_variant_id
      join public.card c on c.id = cv.card_id
      join public.card_category cc on cc.id = c.category_id and cc.code = 'POKEMON'
      where not exists (select 1 from public.card_primary_species x where x.card_id = c.id)
        and not exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id and a.collection_id = v_cid)), true);
  perform set_config('p8b.d4_cards', (select count(distinct cv.card_id)::text
      from public.physical_card pc
      join public.inventory i on i.id = pc.inventory_id and i.owner_user_id = v_owner
      join public.card_variant cv on cv.id = pc.card_variant_id
      join public.card c on c.id = cv.card_id
      join public.card_category cc on cc.id = c.category_id and cc.code = 'POKEMON'
      where not exists (select 1 from public.card_primary_species x where x.card_id = c.id)
        and not exists (select 1 from public.collection_allocation a where a.physical_card_id = pc.id and a.collection_id = v_cid)), true);
  -- D5 independente: posições do escopo NÃO conquistadas com carta da espécie nesta coleção, sem vínculo.
  perform set_config('p8b.d5', (select count(*)::text
      from public.pokedex_position pp
      join public.collection_pokedex_reference cpr on cpr.collection_reference_id = v_ref and cpr.pokedex_id = pp.pokedex_id
      join public.pokemon_species s on s.id = pp.species_id
      where (cpr.scope_kind = 'FULL_REFERENCE' or exists (select 1 from public.collection_pokedex_scope_generation sg
                                                          where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))
        and not exists (select 1 from public.collection_pokedex_position_assignment a
                        join public.collection_allocation ca on ca.id = a.collection_allocation_id
                        where a.pokedex_position_id = pp.id and ca.collection_id = v_cid)
        and exists (select 1 from public.collection_allocation ca
                    join public.physical_card pc on pc.id = ca.physical_card_id
                    join public.card_variant cv on cv.id = pc.card_variant_id
                    join public.card_primary_species x on x.card_id = cv.card_id and x.pokemon_species_id = pp.species_id
                    where ca.collection_id = v_cid
                      and not exists (select 1 from public.collection_pokedex_position_assignment a2 where a2.collection_allocation_id = ca.id))), true);
  -- D6 independente: para as espécies faltantes SEM cópia livre e COM cópia em outra coleção do titular
  -- (definição de ELSEWHERE escrita aqui de forma própria), pares (espécie, coleção) e quantos arquivados.
  with mine as (
    select pc.id, cps.pokemon_species_id as sp, ca.collection_id as coll
    from public.physical_card pc
    join public.inventory i on i.id = pc.inventory_id and i.owner_user_id = v_owner
    join public.card_variant cv on cv.id = pc.card_variant_id
    join public.card c on c.id = cv.card_id
    join public.card_category cc on cc.id = c.category_id and cc.code = 'POKEMON'
    join public.card_primary_species cps on cps.card_id = c.id
    left join public.collection_allocation ca on ca.physical_card_id = pc.id
  ),
  missing as (
    select pp.species_id as sp
    from public.pokedex_position pp
    join public.collection_pokedex_reference cpr on cpr.collection_reference_id = v_ref and cpr.pokedex_id = pp.pokedex_id
    join public.pokemon_species s on s.id = pp.species_id
    where (cpr.scope_kind = 'FULL_REFERENCE' or exists (select 1 from public.collection_pokedex_scope_generation sg
                                                        where sg.collection_reference_id = v_ref and sg.generation_id = s.generation_id))
      and not exists (select 1 from public.collection_pokedex_position_assignment a
                      join public.collection_allocation ca on ca.id = a.collection_allocation_id
                      where a.pokedex_position_id = pp.id and ca.collection_id = v_cid)
      and not exists (select 1 from mine m where m.sp = pp.species_id and m.coll is null)
  ),
  pairs as (
    select distinct m.sp, oc.id, oc.lifecycle_status
    from missing x
    join mine m on m.sp = x.sp and m.coll is not null and m.coll <> v_cid
    join public.collection oc on oc.id = m.coll and oc.owner_user_id = v_owner
  )
  select set_config('p8b.d6_pairs', (select count(*)::text from pairs), true),
         set_config('p8b.d6_archived', (select count(*)::text from pairs where lifecycle_status = 'ARCHIVED'), true)
    into v_t1, v_t2;

  -- 1. anon não executa
  if pg_catalog.has_function_privilege('anon', {proc(SIG_5399)}, 'EXECUTE')
     or pg_catalog.has_function_privilege('anon', {proc(SIG_5400)}, 'EXECUTE') then
    raise exception '5898 FAIL 1: anon executa 5399/5400';
  end if;

  -- Identidade do titular como claim (nada é gravado).
  perform set_config('request.jwt.claims', json_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
end;
$$;

set local role authenticated;

do $$
declare
  v_cid uuid := current_setting('p8b.cid')::uuid;
  v_other uuid := nullif(current_setting('p8b.other_cid'), '')::uuid;
  v_gen_out text := nullif(current_setting('p8b.gen_out'), '');
  v_total bigint; v_sat bigint;
  v_rows integer; v_bad integer;
  v_scope bigint; v_owned bigint; v_missing bigint; v_av bigint; v_el bigint; v_nf bigint; v_held bigint;
  v_s record;
  v_5211 bigint;
  v_sit text;
  v_g record;
  v_list bigint; v_list_distinct bigint; v_list_total bigint;
  v_5204 bigint;
  v_a uuid[]; v_b uuid[];
  v_pairs_seen bigint;
begin
  -- 2. Resumo: linhas GENERATION somam; linha SCOPE = soma; partição das situações
  select count(*) filter (where row_kind = 'GENERATION'), count(*) filter (where row_kind = 'SCOPE'),
         count(*) filter (where available_count + elsewhere_count + not_found_count <> missing_count
                             or owned_count + missing_count <> scope_total)
    into v_rows, v_total, v_bad
    from public.get_my_pokedex_missing_summary(v_cid);
  if v_rows = 0 or v_total <> 1 then raise exception '5898 FAIL 2a: % linhas de geração, % linhas de escopo', v_rows, v_total; end if;
  if v_bad <> 0 then raise exception '5898 FAIL 2b: % linha(s) com soma das situações <> faltantes', v_bad; end if;
  select coalesce(sum(scope_total), 0), coalesce(sum(owned_count), 0), coalesce(sum(missing_count), 0),
         coalesce(sum(available_count), 0), coalesce(sum(elsewhere_count), 0), coalesce(sum(not_found_count), 0),
         coalesce(sum(held_unlinked_count), 0), count(*) filter (where unidentified_copies is not null or unidentified_cards is not null)
    into v_scope, v_owned, v_missing, v_av, v_el, v_nf, v_held, v_bad
    from public.get_my_pokedex_missing_summary(v_cid) where row_kind = 'GENERATION';
  if v_bad <> 0 then raise exception '5898 FAIL 2c: contagens D4 em linha de geração'; end if;
  select * into v_s from public.get_my_pokedex_missing_summary(v_cid) where row_kind = 'SCOPE';
  if v_s.generation_code is not null or v_s.scope_total <> v_scope or v_s.owned_count <> v_owned or v_s.missing_count <> v_missing
     or v_s.available_count <> v_av or v_s.elsewhere_count <> v_el or v_s.not_found_count <> v_nf or v_s.held_unlinked_count <> v_held then
    raise exception '5898 FAIL 2d: linha SCOPE diferente da soma das gerações';
  end if;

  -- 3. Completude canônica (R1)
  select total_positions, satisfied_positions into v_total, v_sat from public.get_my_collection(v_cid);
  if v_scope <> v_total or v_owned <> v_sat then
    raise exception '5898 FAIL 3: resumo (%/%) <> R1 (%/%)', v_owned, v_scope, v_sat, v_total;
  end if;

  -- 4. "Pronto" = prévia do lote (5211), no escopo e por geração
  select coalesce(max(total_count), 0) into v_5211 from public.get_my_pokedex_bulk_link_preview(v_cid, null);
  if v_av <> v_5211 then raise exception '5898 FAIL 4a: prontos % <> 5211 %', v_av, v_5211; end if;
  select count(*) into v_bad
    from public.get_my_pokedex_missing_summary(v_cid) s
   where s.row_kind = 'GENERATION'
     and s.available_count <> (select coalesce(max(b.total_count), 0) from public.get_my_pokedex_bulk_link_preview(v_cid, s.generation_code) b);
  if v_bad <> 0 then raise exception '5898 FAIL 4b: % geração(ões) com prontos <> 5211', v_bad; end if;

  -- 5/6. Estados = 5204; lista = resumo; sem repetição; paginação estável (páginas de 60 = página de 500)
  for v_sit in select unnest(array['AVAILABLE', 'ELSEWHERE', 'NOT_FOUND']) loop
    select count(*) into v_5204 from (
      select acervo_state from public.get_my_pokedex_positions(v_cid, 'MISSING', null, 500, 0)
      union all select acervo_state from public.get_my_pokedex_positions(v_cid, 'MISSING', null, 500, 500)
      union all select acervo_state from public.get_my_pokedex_positions(v_cid, 'MISSING', null, 500, 1000)) x
     where x.acervo_state = v_sit;
    if v_5204 <> (case v_sit when 'AVAILABLE' then v_av when 'ELSEWHERE' then v_el else v_nf end) then
      raise exception '5898 FAIL 5: % = % na 5204, diferente do resumo', v_sit, v_5204;
    end if;

    select count(*), count(distinct pokedex_position_id), coalesce(max(total_count), 0) into v_list, v_list_distinct, v_list_total from (
      {FIVE}(v_cid, v_sit, null, 500, 0)
      union all {FIVE}(v_cid, v_sit, null, 500, 500)
      union all {FIVE}(v_cid, v_sit, null, 500, 1000)) y;
    if v_list <> v_5204 or v_list_distinct <> v_list or v_list_total <> v_list then
      raise exception '5898 FAIL 6a: lista % (%, distintos %, total %) <> %', v_sit, v_list, v_list_distinct, v_list_total, v_5204;
    end if;

    select array_agg(z.pokedex_position_id order by z.ordinality) into v_a
      from {FIVE[14:]}(v_cid, v_sit, null, 500, 0) with ordinality z;
    select array_agg(q.pokedex_position_id order by q0.pg, q.ordinality) into v_b
      from generate_series(0, 8) as q0(pg)
      cross join lateral {FIVE[14:]}(v_cid, v_sit, null, 60, q0.pg * 60) with ordinality q;
    if coalesce(v_a, '{{}}') is distinct from coalesce(v_b[1:cardinality(coalesce(v_a, '{{}}'))], '{{}}')
       or coalesce(cardinality(v_b), 0) <> least(v_list, 540) then
      raise exception '5898 FAIL 6b: paginação de % instável (60 x 500)', v_sit;
    end if;

    -- 6c. Filtro por geração: total da lista = contagem do resumo, para cada geração do escopo
    for v_g in select * from public.get_my_pokedex_missing_summary(v_cid) where row_kind = 'GENERATION' loop
      select coalesce(max(total_count), 0) into v_list_total from {FIVE[14:]}(v_cid, v_sit, v_g.generation_code, 500, 0);
      if v_list_total <> (case v_sit when 'AVAILABLE' then v_g.available_count when 'ELSEWHERE' then v_g.elsewhere_count else v_g.not_found_count end) then
        raise exception '5898 FAIL 6c: % na geração % = % na lista', v_sit, v_g.generation_code, v_list_total;
      end if;
    end loop;
  end loop;

  -- 7. Nenhuma posição em duas situações
  select count(*) - count(distinct pokedex_position_id) into v_bad from (
    select pokedex_position_id from {FIVE[14:]}(v_cid, 'AVAILABLE', null, 500, 0)
    union all select pokedex_position_id from {FIVE[14:]}(v_cid, 'AVAILABLE', null, 500, 500)
    union all select pokedex_position_id from {FIVE[14:]}(v_cid, 'ELSEWHERE', null, 500, 0)
    union all select pokedex_position_id from {FIVE[14:]}(v_cid, 'ELSEWHERE', null, 500, 500)
    union all select pokedex_position_id from {FIVE[14:]}(v_cid, 'NOT_FOUND', null, 500, 0)
    union all select pokedex_position_id from {FIVE[14:]}(v_cid, 'NOT_FOUND', null, 500, 500)
    union all select pokedex_position_id from {FIVE[14:]}(v_cid, 'NOT_FOUND', null, 500, 1000)) z;
  if v_bad <> 0 then raise exception '5898 FAIL 7: % posição(ões) em mais de uma situação', v_bad; end if;

  -- 8. Escopo de gerações: inexistente e fora do escopo → vazio
  if exists ({FIVE}(v_cid, 'NOT_FOUND', 'GENERATION_INEXISTENTE', 500, 0)) then
    raise exception '5898 FAIL 8a: geração inexistente devolveu linhas';
  end if;
  if v_gen_out is not null and exists ({FIVE}(v_cid, 'NOT_FOUND', v_gen_out, 500, 0)) then
    raise exception '5898 FAIL 8b: geração fora do escopo devolveu linhas';
  end if;

  -- 9. D6: nomes e indicador alinhados, ativas antes de arquivadas, total e arquivadas coerentes
  select count(*) into v_bad from (
    {FIVE}(v_cid, 'ELSEWHERE', null, 500, 0)
    union all {FIVE}(v_cid, 'ELSEWHERE', null, 500, 500)) e
   where e.elsewhere_collection_count < 1
      or cardinality(e.elsewhere_collection_names) <> least(e.elsewhere_collection_count, 3)
      or cardinality(e.elsewhere_collection_archived) <> cardinality(e.elsewhere_collection_names)
      or e.elsewhere_archived_count < 0 or e.elsewhere_archived_count > e.elsewhere_collection_count
      or (select count(*) from unnest(e.elsewhere_collection_archived) a where a) > e.elsewhere_archived_count
      or exists (select 1 from unnest(e.elsewhere_collection_archived) with ordinality u(a, i)
                 join unnest(e.elsewhere_collection_archived) with ordinality w(b, j) on j = i + 1
                 where u.a and not w.b)
      or (e.elsewhere_collection_count - e.elsewhere_archived_count >= least(e.elsewhere_collection_count, 3)
          and (select count(*) from unnest(e.elsewhere_collection_archived) a where a) <> 0);
  if v_bad <> 0 then raise exception '5898 FAIL 9a: % linha(s) ELSEWHERE com nomes/arquivadas incoerentes', v_bad; end if;
  select count(*) into v_bad from (
    {FIVE}(v_cid, 'AVAILABLE', null, 500, 0) union all {FIVE}(v_cid, 'NOT_FOUND', null, 500, 0)) a
   where a.elsewhere_collection_count <> 0 or cardinality(a.elsewhere_collection_names) <> 0 or cardinality(a.elsewhere_collection_archived) <> 0;
  if v_bad <> 0 then raise exception '5898 FAIL 9b: nomes fora de ELSEWHERE'; end if;
  -- 9c. independente: total de coleções e de arquivadas por espécie ELSEWHERE = pares calculados à parte
  select coalesce(sum(e.elsewhere_collection_count), 0), coalesce(sum(e.elsewhere_archived_count), 0) into v_pairs_seen, v_list from (
    {FIVE}(v_cid, 'ELSEWHERE', null, 500, 0) union all {FIVE}(v_cid, 'ELSEWHERE', null, 500, 500)) e;
  if v_pairs_seen <> current_setting('p8b.d6_pairs')::bigint or v_list <> current_setting('p8b.d6_archived')::bigint then
    raise exception '5898 FAIL 9c: coleções % (arquivadas %) <> independente % (%)', v_pairs_seen, v_list,
      current_setting('p8b.d6_pairs'), current_setting('p8b.d6_archived');
  end if;

  -- 10. D4 e D5 = contagens independentes
  if v_s.unidentified_copies <> current_setting('p8b.d4_copies')::integer
     or v_s.unidentified_cards <> current_setting('p8b.d4_cards')::integer then
    raise exception '5898 FAIL 10a: D4 % / % <> independente % / %', v_s.unidentified_copies, v_s.unidentified_cards,
      current_setting('p8b.d4_copies'), current_setting('p8b.d4_cards');
  end if;
  if v_held <> current_setting('p8b.d5')::bigint then
    raise exception '5898 FAIL 10b: D5 % <> independente %', v_held, current_setting('p8b.d5');
  end if;

  -- 11. Parâmetros inválidos (22023)
  begin
    perform 1 from {FIVE[14:]}(v_cid, 'OWNED', null, 10, 0);
    raise exception '5898 FAIL 11a: OWNED aceita como situação';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform 1 from {FIVE[14:]}(v_cid, 'AVAILABLE', null, 501, 0);
    raise exception '5898 FAIL 11b: limite > 500 aceito';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform 1 from {FIVE[14:]}(v_cid, 'AVAILABLE', null, 10, 2001);
    raise exception '5898 FAIL 11c: offset > 2000 aceito';
  exception when invalid_parameter_value then null;
  end;

  -- 12. Coleção que não é Pokédex → zero linhas
  if v_other is not null and (exists (select 1 from public.get_my_pokedex_missing_summary(v_other))
                              or exists ({FIVE}(v_other, 'NOT_FOUND', null, 500, 0))) then
    raise exception '5898 FAIL 12: coleção que não é Pokédex devolveu linhas';
  end if;

  raise notice '5898 titular: escopo %, conquistados %, faltantes %, prontos %, outra coleção %, sem carta %, D5 %, D4 %/%',
    v_scope, v_owned, v_missing, v_av, v_el, v_nf, v_held, v_s.unidentified_copies, v_s.unidentified_cards;
end;
$$;

-- 13. Sem sessão: recusa 28000
select set_config('request.jwt.claims', '{{}}', true) is not null as sem_sessao;

do $$
declare
  v_cid uuid := current_setting('p8b.cid')::uuid;
begin
  begin
    perform 1 from public.get_my_pokedex_missing_summary(v_cid);
    raise exception '5898 FAIL 13a: 5399 sem sessão não recusou';
  exception when sqlstate '28000' then null;
  end;
  begin
    perform 1 from {FIVE[14:]}(v_cid, 'NOT_FOUND', null, 10, 0);
    raise exception '5898 FAIL 13b: 5400 sem sessão não recusou';
  exception when sqlstate '28000' then null;
  end;
end;
$$;

-- 14. Isolamento: outra conta (fictícia) não vê nada desta coleção
select set_config('request.jwt.claims', '{{"sub":"00000000-0000-4000-8000-000000000000","role":"authenticated"}}', true) is not null as outra_conta;

do $$
declare
  v_cid uuid := current_setting('p8b.cid')::uuid;
begin
  if exists (select 1 from public.get_my_pokedex_missing_summary(v_cid))
     or exists ({FIVE}(v_cid, 'NOT_FOUND', null, 500, 0))
     or exists ({FIVE}(v_cid, 'AVAILABLE', null, 500, 0))
     or exists ({FIVE}(v_cid, 'ELSEWHERE', null, 500, 0)) then
    raise exception '5898 FAIL 14: outra conta leu a coleção do titular';
  end if;
end;
$$;

-- 15. Sentinela final: só é alcançada se todas as verificações acima passaram. Aborta SEMPRE a
--     transação implícita (nada persiste); SQLSTATE próprio e mensagem fixa = PASS.
do $$
begin
  raise exception using errcode = 'P8BOK', message = '5898 PASS';
end;
$$;
"""


def write(name, text):
    data = text.encode("utf-8")
    (HERE / name).write_bytes(data)
    return hashlib.sha256(data).hexdigest()


def manifest(name, head, steps, h):
    m = head + "".join(f"{i}|{PKG}\\{n}|{h[n]}|{mode}\n" for i, (n, mode) in enumerate(steps, 1))
    return write(name, m)


# Artefatos da rodada A substituídos pela migration única (N2): não podem ficar no pacote.
OBSOLETE = (
    "5399_create_get_my_pokedex_missing_summary_function.sql",
    "5400_create_get_my_pokedex_missing_positions_function.sql",
    "ROLLBACK_5399.sql",
    "ROLLBACK_5400.sql",
)


def main():
    for n in OBSOLETE:
        (HERE / n).unlink(missing_ok=True)
    h = {n: write(n, t) for n, t in {
        MIGRATION_NAME: MIGRATION,
        "P8B_PRE_readonly.sql": PRE,
        "P8B_POST_readonly.sql": POST,
        "ROLLBACK_5399_5400.sql": ROLLBACK,
        "5898_validate_pokedex_missing_by_situation.sql": HARNESS,
    }.items()}
    head = "# Pokédex P8-B / 5399+5400 — manifesto do executor por arquivo (STD-005 §3, v1.4). passo|arquivo|sha256|modo\n"
    h["P8B_MANIFEST.txt"] = manifest("P8B_MANIFEST.txt", head, [
        ("P8B_PRE_readonly.sql", "gate"),
        (MIGRATION_NAME, "write"),
        ("P8B_POST_readonly.sql", "gate"),
    ], h)
    vhead = "# Pokédex P8-B / 5898 — validação funcional (transação revertida; autorização própria). passo|arquivo|sha256|modo\n"
    h["P8B_VALIDATION_MANIFEST.txt"] = manifest("P8B_VALIDATION_MANIFEST.txt", vhead, [
        ("P8B_POST_readonly.sql", "gate"),
        ("5898_validate_pokedex_missing_by_situation.sql", "write"),
    ], h)
    for n, v in h.items():
        print(f"{v}  {n}")
    print(f"md5 corpo 5399: {MD5_5399}")
    print(f"md5 corpo 5400: {MD5_5400}")


if __name__ == "__main__":
    main()
