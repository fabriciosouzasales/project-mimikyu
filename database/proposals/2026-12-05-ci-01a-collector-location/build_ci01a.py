"""CI-01A — gerador determinístico do pacote de localização do colecionador.

Lê o retrato da API de Localidades do IBGE (source/ibge_municipios_2026-12-05.csv) e gera:
  5407_create_geo_br_reference.sql      referência de UFs e municípios (dado público, leitura autenticada)
  5408_create_collector_location.sql    localização privada do colecionador + RPCs do titular
  CI01A_PRE_readonly.sql / CI01A_POST_readonly.sql   gates (um SELECT cada)
  5902_validate_ci01a_collector_location.sql          validação em transação somente leitura (sentinela C1AOK)
  ROLLBACK_5407_5408.sql
  CI01A_MANIFEST.txt / CI01A_VALIDATION_MANIFEST.txt
Executar a partir desta pasta: python build_ci01a.py   (conferir: python static_check_ci01a.py)
"""
import csv
import hashlib
import os
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
REL = "database\\proposals\\2026-12-05-ci-01a-collector-location\\"
SRC = os.path.join(HERE, "source", "ibge_municipios_2026-12-05.csv")
EXPECTED_MUNICIPALITIES = 5571
EXPECTED_UFS = 27


def search_key(name: str) -> str:
    """Mesma regra de web/lib/location/search.ts: NFD sem diacríticos, minúsculas, espaços únicos."""
    s = unicodedata.normalize("NFD", name)
    s = "".join(c for c in s if unicodedata.category(c) != "Mn")
    return " ".join(s.lower().split())


def fix_region_name(name: str) -> str:
    # A API devolve "¿" no lugar do travessão em 8 regiões imediatas (ex.: "Ilhéus ¿ Itabuna").
    return name.replace(" ¿ ", " – ")


def q(s: str) -> str:
    return "'" + s.replace("'", "''") + "'"


def load():
    with open(SRC, encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f))
    ufs = {}
    mun = []
    for r in rows:
        uf = int(r["uf_id"])
        ufs.setdefault(uf, (r["uf_sigla"], r["uf_nome"]))
        assert ufs[uf] == (r["uf_sigla"], r["uf_nome"]), r
        code = int(r["municipio_id"])
        assert code // 100000 == uf, r
        name = r["municipio_nome"].strip()
        assert 2 <= len(name) <= 80 and "¿" not in name, r
        reg = fix_region_name(r["regiao_imediata_nome_original"].strip())
        assert "¿" not in reg, r
        mun.append((code, uf, name, search_key(name), int(r["regiao_imediata_id"]), reg))
    mun.sort()
    assert len(mun) == EXPECTED_MUNICIPALITIES and len(ufs) == EXPECTED_UFS
    assert len({m[0] for m in mun}) == len(mun)
    assert len({(m[1], m[2]) for m in mun}) == len(mun), "homônimo na mesma UF"
    return dict(sorted(ufs.items())), mun


def data_md5(mun):
    # Igual a: md5(string_agg(code||'|'||federative_unit_code||'|'||name||'|'||immediate_region_code||'|'||immediate_region_name, E'\n' order by code))
    txt = "\n".join(f"{c}|{u}|{n}|{rc}|{rn}" for c, u, n, _, rc, rn in mun)
    return hashlib.md5(txt.encode("utf-8")).hexdigest()


HEADER = """/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: {query}
Versão......: 1.1 (2026-12-05, CI-01A-VALIDATION-01: CEP com formato válido ≠ CEP confirmado;
              1.0: CI-01A-IMPLEMENTATION-01, rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (CI01A_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5407 → 5408 → POST (gate).
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md (D-01, D-02, D-04, D-05)
{body}================================================================
*/
"""


def build_5407(ufs, mun):
    body = """Objetivo....: referência pública de UFs e municípios brasileiros (IBGE) para o cadastro de
              localização do colecionador. Dado público, não pessoal; leitura só para usuários
              autenticados (a interface só usa em Meu perfil/Configurações); escrita só por migration.
Fonte.......: API de Localidades do IBGE (servicodados.ibge.gov.br/api/v1/localidades,
              view=nivelado), retrato de 2026-12-05 em source/ibge_municipios_2026-12-05.csv:
              {n} registros municipais (inclui o Distrito Federal e o Distrito Estadual de Fernando
              de Noronha, que a API lista como município) e {u} UFs. Nomes de região imediata com U+00BF
              (ponto de interrogação invertido) no lugar do travessão (8 casos) corrigidos para "–".
Regras......: código IBGE de 7 dígitos é a identidade estável (nunca o nome — {h} nomes se repetem
              entre UFs; nenhum se repete na mesma UF); município sempre ligado à sua UF (os 2
              primeiros dígitos do código = UF, conferido por CHECK); name_search = nome sem acento,
              minúsculo, espaços únicos (mesma regra de web/lib/location/search.ts) para busca por UF.
              Região imediata guardada para uso futuro (faixa "na sua região", CI-01B+); não exposta
              a terceiros.
Atualização.: nova versão da referência = nova migration (nunca edição manual); municípios só são
              removidos se não houver localização apontando para eles (FK RESTRICT).
""".format(n=len(mun), u=len(ufs), h=_homonyms(mun))
    out = [HEADER.format(query="5407 - geo_br_federative_unit + geo_br_municipality (referência IBGE)", body=body)]
    out.append("begin;\n\n")
    out.append("""create table public.geo_br_federative_unit (
  code     smallint not null,
  acronym  text     not null,
  name     text     not null,
  constraint pk_geo_br_federative_unit primary key (code),
  constraint uq_geo_br_federative_unit_acronym unique (acronym),
  constraint chk_geo_br_federative_unit_code check (code between 11 and 53),
  constraint chk_geo_br_federative_unit_acronym check (acronym ~ '^[A-Z]{2}$'),
  constraint chk_geo_br_federative_unit_name check (char_length(name) between 2 and 40)
);

create table public.geo_br_municipality (
  code                   integer  not null,
  federative_unit_code   smallint not null,
  name                   text     not null,
  name_search            text     not null,
  immediate_region_code  integer  not null,
  immediate_region_name  text     not null,
  constraint pk_geo_br_municipality primary key (code),
  constraint uq_geo_br_municipality_code_uf unique (code, federative_unit_code),
  constraint uq_geo_br_municipality_uf_name unique (federative_unit_code, name),
  constraint fk_geo_br_municipality_uf foreign key (federative_unit_code)
    references public.geo_br_federative_unit (code) on update restrict on delete restrict,
  constraint chk_geo_br_municipality_code check (code between 1100000 and 5399999 and code / 100000 = federative_unit_code),
  constraint chk_geo_br_municipality_name check (char_length(name) between 2 and 80 and name = btrim(name)),
  constraint chk_geo_br_municipality_name_search check (char_length(name_search) between 2 and 80),
  constraint chk_geo_br_municipality_region check (immediate_region_code between 110000 and 539999)
);

create index ix_geo_br_municipality_uf_search on public.geo_br_municipality (federative_unit_code, name_search);

""")
    out.append("insert into public.geo_br_federative_unit (code, acronym, name) values\n")
    out.append(",\n".join(f"  ({c}, {q(a)}, {q(n)})" for c, (a, n) in ufs.items()))
    out.append(";\n\n")
    out.append("insert into public.geo_br_municipality (code, federative_unit_code, name, name_search, immediate_region_code, immediate_region_name) values\n")
    out.append(",\n".join(f"  ({c}, {u}, {q(n)}, {q(s)}, {rc}, {q(rn)})" for c, u, n, s, rc, rn in mun))
    out.append(";\n\n")
    out.append("""alter table public.geo_br_federative_unit enable row level security;
alter table public.geo_br_municipality enable row level security;

create policy geo_br_federative_unit_select_authenticated on public.geo_br_federative_unit
  for select to authenticated using (true);
create policy geo_br_municipality_select_authenticated on public.geo_br_municipality
  for select to authenticated using (true);

revoke all on table public.geo_br_federative_unit from public;
revoke all on table public.geo_br_federative_unit from anon;
revoke all on table public.geo_br_federative_unit from authenticated;
revoke all on table public.geo_br_municipality from public;
revoke all on table public.geo_br_municipality from anon;
revoke all on table public.geo_br_municipality from authenticated;
grant select on table public.geo_br_federative_unit to authenticated;
grant select on table public.geo_br_municipality to authenticated;

""")
    out.append(f"""do $chk$
begin
  if (select count(*) from public.geo_br_federative_unit) <> {len(ufs)}
     or (select count(*) from public.geo_br_municipality) <> {len(mun)} then
    raise exception 'CI-01A 5407: contagem divergente';
  end if;
  if (select md5(string_agg(m.code || '|' || m.federative_unit_code || '|' || m.name || '|' || m.immediate_region_code || '|' || m.immediate_region_name, E'\\n' order by m.code))
        from public.geo_br_municipality m) <> '{data_md5(mun)}' then
    raise exception 'CI-01A 5407: conteúdo divergente do retrato do IBGE';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
""")
    return "".join(out)


def _homonyms(mun):
    from collections import Counter
    c = Counter(m[2] for m in mun)
    return sum(1 for v in c.values() if v > 1)


SQL_5408_BODY = """Objetivo....: localização PRIVADA do colecionador (D-01: entidade própria, separada de user_profile).
              Brasil apenas na V1 (D-02, country_code = 'BR' por CHECK, mantido no dado para expansão);
              UF, município (lista fechada, coerente com a UF), bairro obrigatório (D-04) e CEP completo
              de 8 dígitos obrigatório (D-05). Sem rua, número, complemento ou coordenada.
Acesso......: tabela com RLS ligada, NENHUMA política e nenhum privilégio para anon/authenticated:
              só as três funções do titular abaixo (SECURITY DEFINER, search_path vazio, auth.uid()
              obrigatório). Nenhuma leitura de terceiros, nenhuma função administrativa, nenhum uso em
              compartilhamento, Dashboard ou relatórios.
Contrato....:
  get_my_collector_location()            → 0 ou 1 linha do titular (com nomes de UF e município)
  set_my_collector_location(p_federative_unit_code integer, p_municipality_code integer,
                            p_neighborhood text, p_postal_code text)
                                         → grava (insert ou update, idempotente) e devolve a linha
  clear_my_collector_location()          → apaga a do titular; true se havia
Erros.......: 28000 NOT_AUTHENTICATED; 22023 INVALID_STATE | INVALID_MUNICIPALITY |
              MUNICIPALITY_STATE_MISMATCH | INVALID_NEIGHBORHOOD | INVALID_POSTAL_CODE.
Bairro......: espaços aparados e colapsados; 2–80 caracteres; ao menos uma letra; sem caracteres de
              controle nem < > { } [ ] \\ @. Grafia preservada (sem caixa forçada). Nomes iguais NÃO
              são tratados como a mesma região (matching por bairro é incremento posterior).
CEP.........: aceita "00000000" ou "00000-000" (espaços nas pontas); guarda 8 dígitos; "00000000" recusado.
              A conferência CEP × município é feita pela aplicação (consulta externa, quando disponível);
              o banco garante formato e coerência UF × município. Limitação registrada no README.
updated_at..: só muda quando algum valor muda (repetir o mesmo salvamento não altera nada).
Conferência.: postal_code_status separa CEP com FORMATO válido de CEP GEOGRAFICAMENTE CONFIRMADO
              (CI-01A-VALIDATION-01). Toda gravação pelo titular grava 'UNVERIFIED'; mudar CEP ou
              município volta a 'UNVERIFIED' e apaga postal_code_confirmed_at. 'CONFIRMED' só pode ser
              gravado por um caminho privilegiado de reconferência no servidor (ainda não existe; previsto
              antes do CI-01B) — nenhuma função exposta ao titular o grava. A Conexão Inteligente só pode
              tratar como equivalência por CEP/bairro o que estiver 'CONFIRMED'; o município (lista fechada,
              FK composta) é dado DECLARADO, não confirmado pelo CEP.
"""


def build_5408():
    out = [HEADER.format(query="5408 - collector_location + get/set/clear_my_collector_location", body=SQL_5408_BODY)]
    out.append("""begin;

create table public.collector_location (
  user_id               uuid        not null,
  country_code          text        not null default 'BR',
  federative_unit_code  smallint    not null,
  municipality_code     integer     not null,
  neighborhood          text        not null,
  postal_code           text        not null,
  postal_code_status    text        not null default 'UNVERIFIED',
  postal_code_confirmed_at timestamptz null,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  constraint pk_collector_location primary key (user_id),
  constraint fk_collector_location_user foreign key (user_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_collector_location_municipality foreign key (municipality_code, federative_unit_code)
    references public.geo_br_municipality (code, federative_unit_code) on update restrict on delete restrict,
  constraint chk_collector_location_country check (country_code = 'BR'),
  constraint chk_collector_location_neighborhood check (
    char_length(neighborhood) between 2 and 80
    and neighborhood = btrim(regexp_replace(neighborhood, '[[:space:]]+', ' ', 'g'))
    and neighborhood ~ '[A-Za-zÀ-ÖØ-öø-ÿ]'
    and neighborhood !~ '[[:cntrl:]<>{}\\[\\]\\\\@]'
  ),
  constraint chk_collector_location_postal_code check (postal_code ~ '^[0-9]{8}$' and postal_code <> '00000000'),
  constraint chk_collector_location_postal_status check (
    postal_code_status in ('UNVERIFIED', 'CONFIRMED')
    and (postal_code_status = 'CONFIRMED') = (postal_code_confirmed_at is not null)
  )
);

create index ix_collector_location_municipality on public.collector_location (municipality_code);

alter table public.collector_location enable row level security;

revoke all on table public.collector_location from public;
revoke all on table public.collector_location from anon;
revoke all on table public.collector_location from authenticated;

create function public.get_my_collector_location()
returns table (
  country_code            text,
  federative_unit_code    integer,
  federative_unit_acronym text,
  federative_unit_name    text,
  municipality_code       integer,
  municipality_name       text,
  neighborhood            text,
  postal_code             text,
  postal_code_status      text,
  updated_at              timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return query
    select l.country_code, l.federative_unit_code::integer, u.acronym, u.name,
           l.municipality_code, m.name, l.neighborhood, l.postal_code, l.postal_code_status, l.updated_at
      from public.collector_location l
      join public.geo_br_municipality m on m.code = l.municipality_code
      join public.geo_br_federative_unit u on u.code = l.federative_unit_code
     where l.user_id = v_uid;
end
$fn$;

create function public.set_my_collector_location(
  p_federative_unit_code integer,
  p_municipality_code    integer,
  p_neighborhood         text,
  p_postal_code          text
)
returns table (
  country_code            text,
  federative_unit_code    integer,
  federative_unit_acronym text,
  federative_unit_name    text,
  municipality_code       integer,
  municipality_name       text,
  neighborhood            text,
  postal_code             text,
  postal_code_status      text,
  updated_at              timestamptz
)
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_nb  text;
  v_cep text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if p_federative_unit_code is null
     or not exists (select 1 from public.geo_br_federative_unit u where u.code = p_federative_unit_code) then
    raise exception 'INVALID_STATE' using errcode = '22023';
  end if;
  if p_municipality_code is null
     or not exists (select 1 from public.geo_br_municipality m where m.code = p_municipality_code) then
    raise exception 'INVALID_MUNICIPALITY' using errcode = '22023';
  end if;
  if not exists (select 1 from public.geo_br_municipality m
                  where m.code = p_municipality_code and m.federative_unit_code = p_federative_unit_code) then
    raise exception 'MUNICIPALITY_STATE_MISMATCH' using errcode = '22023';
  end if;

  v_nb := btrim(regexp_replace(coalesce(p_neighborhood, ''), '[[:space:]]+', ' ', 'g'));
  if char_length(v_nb) not between 2 and 80
     or v_nb !~ '[A-Za-zÀ-ÖØ-öø-ÿ]'
     or v_nb ~ '[[:cntrl:]<>{}\\[\\]\\\\@]' then
    raise exception 'INVALID_NEIGHBORHOOD' using errcode = '22023';
  end if;

  if coalesce(p_postal_code, '') !~ '^[[:space:]]*[0-9]{5}-?[0-9]{3}[[:space:]]*$' then
    raise exception 'INVALID_POSTAL_CODE' using errcode = '22023';
  end if;
  v_cep := regexp_replace(p_postal_code, '[^0-9]', '', 'g');
  if v_cep = '00000000' then
    raise exception 'INVALID_POSTAL_CODE' using errcode = '22023';
  end if;

  insert into public.collector_location as l
         (user_id, country_code, federative_unit_code, municipality_code, neighborhood, postal_code,
          postal_code_status, postal_code_confirmed_at)
  values (v_uid, 'BR', p_federative_unit_code::smallint, p_municipality_code, v_nb, v_cep, 'UNVERIFIED', null)
  on conflict on constraint pk_collector_location do update
     set federative_unit_code = excluded.federative_unit_code,
         municipality_code    = excluded.municipality_code,
         neighborhood         = excluded.neighborhood,
         postal_code          = excluded.postal_code,
         postal_code_status   = case when (l.postal_code, l.municipality_code) is distinct from (excluded.postal_code, excluded.municipality_code)
                                     then 'UNVERIFIED' else l.postal_code_status end,
         postal_code_confirmed_at = case when (l.postal_code, l.municipality_code) is distinct from (excluded.postal_code, excluded.municipality_code)
                                     then null else l.postal_code_confirmed_at end,
         updated_at           = now()
   where (l.federative_unit_code, l.municipality_code, l.neighborhood, l.postal_code)
         is distinct from
         (excluded.federative_unit_code, excluded.municipality_code, excluded.neighborhood, excluded.postal_code);

  return query
    select l.country_code, l.federative_unit_code::integer, u.acronym, u.name,
           l.municipality_code, m.name, l.neighborhood, l.postal_code, l.postal_code_status, l.updated_at
      from public.collector_location l
      join public.geo_br_municipality m on m.code = l.municipality_code
      join public.geo_br_federative_unit u on u.code = l.federative_unit_code
     where l.user_id = v_uid;
end
$fn$;

create function public.clear_my_collector_location()
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_n   integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  delete from public.collector_location l where l.user_id = v_uid;
  get diagnostics v_n = row_count;
  return v_n > 0;
end
$fn$;

revoke all on function public.get_my_collector_location() from public;
revoke all on function public.get_my_collector_location() from anon;
revoke all on function public.set_my_collector_location(integer, integer, text, text) from public;
revoke all on function public.set_my_collector_location(integer, integer, text, text) from anon;
revoke all on function public.clear_my_collector_location() from public;
revoke all on function public.clear_my_collector_location() from anon;
grant execute on function public.get_my_collector_location() to authenticated;
grant execute on function public.set_my_collector_location(integer, integer, text, text) to authenticated;
grant execute on function public.clear_my_collector_location() to authenticated;

notify pgrst, 'reload schema';

commit;
""")
    return "".join(out)


PRE = """/*
CI-01A — PRE SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Confere que nada do pacote existe, que auth.users e auth.uid() existem e que o papel pode criar.
*/

select jsonb_build_object(
  'executor',            current_user,
  'objetos_ausentes',    to_regclass('public.geo_br_federative_unit') is null
                         and to_regclass('public.geo_br_municipality') is null
                         and to_regclass('public.collector_location') is null
                         and to_regprocedure('public.get_my_collector_location()') is null
                         and to_regprocedure('public.set_my_collector_location(integer, integer, text, text)') is null
                         and to_regprocedure('public.clear_my_collector_location()') is null,
  'auth_disponivel',     to_regclass('auth.users') is not null and to_regprocedure('auth.uid()') is not null,
  'perfil_intacto',      to_regclass('public.user_profile') is not null
                         and not exists (select 1 from pg_catalog.pg_attribute a
                                          where a.attrelid = 'public.user_profile'::regclass and a.attnum > 0 and not a.attisdropped
                                            and a.attname in ('neighborhood', 'postal_code', 'municipality_code')),
  'pode_criar',          pg_catalog.has_schema_privilege(current_user, 'public', 'CREATE')
) as ci01a_pre;
"""


def build_post(mun):
    return """/*
CI-01A — POST SOMENTE LEITURA (um SELECT, modo gate). PASS = todos os booleanos true.
Referência completa e íntegra; localização sem acesso direto; funções do titular com o contrato de segurança.
*/

select jsonb_build_object(
  'executor',               current_user,
  'referencia_contagens',   (select count(*) from public.geo_br_federative_unit) = {u}
                            and (select count(*) from public.geo_br_municipality) = {n},
  'referencia_conteudo',    (select md5(string_agg(m.code || '|' || m.federative_unit_code || '|' || m.name || '|' || m.immediate_region_code || '|' || m.immediate_region_name, E'\\n' order by m.code))
                               from public.geo_br_municipality m) = '{md5}',
  'referencia_rls',         (select bool_and(c.relrowsecurity) from pg_catalog.pg_class c
                              where c.oid in ('public.geo_br_federative_unit'::regclass, 'public.geo_br_municipality'::regclass))
                            and (select count(*) from pg_catalog.pg_policies p
                                  where p.schemaname = 'public' and p.tablename in ('geo_br_federative_unit', 'geo_br_municipality')
                                    and p.cmd = 'SELECT' and p.roles = '{{authenticated}}'::name[]) = 2
                            and (select count(*) from pg_catalog.pg_policies p
                                  where p.schemaname = 'public' and p.tablename in ('geo_br_federative_unit', 'geo_br_municipality')) = 2,
  'referencia_privilegios', pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality', 'SELECT')
                            and pg_catalog.has_table_privilege('authenticated', 'public.geo_br_federative_unit', 'SELECT')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_municipality', 'INSERT,UPDATE,DELETE,TRUNCATE')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.geo_br_federative_unit', 'INSERT,UPDATE,DELETE,TRUNCATE')
                            and not pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE')
                            and not pg_catalog.has_table_privilege('anon', 'public.geo_br_federative_unit', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'),
  'localizacao_fechada',    (select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'public.collector_location'::regclass)
                            and not exists (select 1 from pg_catalog.pg_policies p where p.schemaname = 'public' and p.tablename = 'collector_location')
                            and not pg_catalog.has_table_privilege('anon', 'public.collector_location', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
                            and not pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),
  'localizacao_vazia',      not exists (select 1 from public.collector_location),
  'conferencia_padrao',     (select a.attnotnull and pg_catalog.pg_get_expr(d.adbin, d.adrelid) = '''UNVERIFIED''::text'
                               from pg_catalog.pg_attribute a
                               join pg_catalog.pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
                              where a.attrelid = 'public.collector_location'::regclass and a.attname = 'postal_code_status'),
  'funcoes_seguras',        (select count(*) from pg_catalog.pg_proc p
                              where p.oid in (to_regprocedure('public.get_my_collector_location()'),
                                              to_regprocedure('public.set_my_collector_location(integer, integer, text, text)'),
                                              to_regprocedure('public.clear_my_collector_location()'))
                                and p.prosecdef and p.proconfig = array['search_path=""']) = 3,
  'funcoes_execucao',       pg_catalog.has_function_privilege('authenticated', 'public.get_my_collector_location()', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.set_my_collector_location(integer, integer, text, text)', 'EXECUTE')
                            and pg_catalog.has_function_privilege('authenticated', 'public.clear_my_collector_location()', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('anon', 'public.get_my_collector_location()', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('anon', 'public.set_my_collector_location(integer, integer, text, text)', 'EXECUTE')
                            and not pg_catalog.has_function_privilege('anon', 'public.clear_my_collector_location()', 'EXECUTE'),
  'restricoes',             (select count(*) from pg_catalog.pg_constraint c
                              where c.conrelid = 'public.collector_location'::regclass
                                and c.conname in ('pk_collector_location', 'fk_collector_location_user', 'fk_collector_location_municipality',
                                                  'chk_collector_location_country', 'chk_collector_location_neighborhood',
                                                  'chk_collector_location_postal_code', 'chk_collector_location_postal_status')) = 7,
  'perfil_intacto',         not exists (select 1 from pg_catalog.pg_attribute a
                                         where a.attrelid = 'public.user_profile'::regclass and a.attnum > 0 and not a.attisdropped
                                           and a.attname in ('neighborhood', 'postal_code', 'municipality_code'))
) as ci01a_post;
""".format(u=EXPECTED_UFS, n=EXPECTED_MUNICIPALITIES, md5=data_md5(mun))


VALIDATE = r"""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5902 - Validação funcional e de isolamento da localização do colecionador (CI-01A)
Versão......: 1.0 (2026-12-05, CI-01A-IMPLEMENTATION-01, rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Só depois de 5407/5408 confirmadas, pelo executor
              (CI01A_VALIDATION_MANIFEST.txt), com autorização expressa.
Canal.......: modo WRITE no manifesto só porque o executor v1.4 aceita em gate/read apenas um SELECT
              único (precedentes 5898/5899/5900). Nada é gravado: a primeira instrução do bloco é
              SET TRANSACTION READ ONLY (conferida); o bloco só simula identidades fictícias por
              set_config local; termina SEMPRE em exceção. Sem conta de teste, sem dado de usuário real.
Resultado...: PASS = erro com SQLSTATE C1AOK e texto "5902 PASS"; qualquer outro erro = FAIL.
Cobre.......: 1 sem identidade → 28000 nas três funções; 2 identidade fictícia → leitura vazia;
              3 entradas inválidas → 22023 com o código certo (UF, município, UF × município, bairro,
              CEP); 4 entrada válida chega à gravação (barrada só pelo modo somente leitura, 25006);
              5 privilégios: anon e authenticated sem acesso direto à tabela; anon sem EXECUTE.
Não cobre...: gravação real e leitura pelo PostgREST com JWT real (homologação pela interface, com a
              conta do proprietário), concorrência.
================================================================
*/

do $v$
declare
  v_ghost uuid := gen_random_uuid();
  v_code  text;
  v_msg   text;
  v_n     integer;
  v_sp    integer;
  v_rj    integer;
  v_checks integer := 0;
begin
  set transaction read only;
  if current_setting('transaction_read_only') <> 'on' then
    raise exception '5902 FAIL 0: transação não ficou somente leitura';
  end if;
  if to_regprocedure('public.set_my_collector_location(integer, integer, text, text)') is null then
    raise exception '5902 FAIL 0: 5408 ausente';
  end if;
  select m.code into v_sp from public.geo_br_municipality m where m.federative_unit_code = 35 and m.name = 'São Paulo';
  select m.code into v_rj from public.geo_br_municipality m where m.federative_unit_code = 33 and m.name = 'Rio de Janeiro';
  if v_sp is distinct from 3550308 or v_rj is distinct from 3304557 then
    raise exception '5902 FAIL 0: referência sem as capitais esperadas';
  end if;

  -- 1. sem identidade
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  begin
    perform * from public.get_my_collector_location();
    raise exception '5902 FAIL 1: leitura sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', '01310-100');
    raise exception '5902 FAIL 1: gravação sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;
  begin
    perform public.clear_my_collector_location();
    raise exception '5902 FAIL 1: remoção sem identidade';
  exception when sqlstate '28000' then v_checks := v_checks + 1;
  end;

  -- 2. identidade fictícia
  perform set_config('request.jwt.claim.sub', v_ghost::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_ghost, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from v_ghost then
    raise exception '5902 FAIL 2: auth.uid() não assumiu a identidade fictícia';
  end if;
  select count(*) into v_n from public.get_my_collector_location();
  if v_n <> 0 then raise exception '5902 FAIL 2: identidade fictícia com localização'; end if;
  v_checks := v_checks + 1;

  -- 3. entradas inválidas
  for v_code, v_msg in
    select * from (values
      ('INVALID_STATE',               'uf=99'),
      ('INVALID_MUNICIPALITY',        'mun=1'),
      ('MUNICIPALITY_STATE_MISMATCH', 'rj-em-sp'),
      ('INVALID_NEIGHBORHOOD',        'vazio'),
      ('INVALID_NEIGHBORHOOD',        'um-char'),
      ('INVALID_NEIGHBORHOOD',        'so-digitos'),
      ('INVALID_NEIGHBORHOOD',        'tag'),
      ('INVALID_POSTAL_CODE',         'curto'),
      ('INVALID_POSTAL_CODE',         'zeros'),
      ('INVALID_POSTAL_CODE',         'letras')
    ) t(c, m)
  loop
    begin
      case v_msg
        when 'uf=99'      then perform * from public.set_my_collector_location(99, v_sp, 'Bela Vista', '01310100');
        when 'mun=1'      then perform * from public.set_my_collector_location(35, 1, 'Bela Vista', '01310100');
        when 'rj-em-sp'   then perform * from public.set_my_collector_location(35, v_rj, 'Bela Vista', '01310100');
        when 'vazio'      then perform * from public.set_my_collector_location(35, v_sp, '   ', '01310100');
        when 'um-char'    then perform * from public.set_my_collector_location(35, v_sp, 'A', '01310100');
        when 'so-digitos' then perform * from public.set_my_collector_location(35, v_sp, '12345', '01310100');
        when 'tag'        then perform * from public.set_my_collector_location(35, v_sp, 'Centro<b>', '01310100');
        when 'curto'      then perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', '0131010');
        when 'zeros'      then perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', '00000-000');
        when 'letras'     then perform * from public.set_my_collector_location(35, v_sp, 'Bela Vista', 'abc01310100');
      end case;
      raise exception '5902 FAIL 3: % aceito', v_msg;
    exception when sqlstate '22023' then
      get stacked diagnostics v_msg = message_text;
      if v_msg <> v_code then raise exception '5902 FAIL 3: esperado %, obtido %', v_code, v_msg; end if;
      v_checks := v_checks + 1;
    end;
  end loop;

  -- 4. entrada válida chega à gravação (barrada pelo modo somente leitura)
  begin
    perform * from public.set_my_collector_location(35, v_sp, '  Bela   Vista ', ' 01310-100 ');
    raise exception '5902 FAIL 4: gravação aceita em transação somente leitura';
  exception when sqlstate '25006' then v_checks := v_checks + 1;
  end;

  -- 5. privilégios
  if pg_catalog.has_table_privilege('authenticated', 'public.collector_location', 'SELECT')
     or pg_catalog.has_table_privilege('anon', 'public.collector_location', 'SELECT')
     or pg_catalog.has_table_privilege('anon', 'public.geo_br_municipality', 'SELECT')
     or pg_catalog.has_function_privilege('anon', 'public.get_my_collector_location()', 'EXECUTE') then
    raise exception '5902 FAIL 5: privilégio indevido';
  end if;
  v_checks := v_checks + 1;

  raise exception '5902 PASS verificacoes=%', v_checks using errcode = 'C1AOK';
end
$v$;
"""


ROLLBACK = """/*
CI-01A — ROLLBACK de 5408 e 5407 (proposto; só com autorização). Recusa se houver localização
cadastrada (dado pessoal: a remoção do dado do usuário não é efeito colateral de rollback).
*/

begin;

do $guard$
begin
  if to_regclass('public.collector_location') is not null
     and exists (select 1 from public.collector_location) then
    raise exception 'ROLLBACK CI-01A recusado: existem localizações cadastradas';
  end if;
end
$guard$;

drop function if exists public.clear_my_collector_location();
drop function if exists public.set_my_collector_location(integer, integer, text, text);
drop function if exists public.get_my_collector_location();
drop table if exists public.collector_location;
drop table if exists public.geo_br_municipality;
drop table if exists public.geo_br_federative_unit;

do $chk$
begin
  if to_regclass('public.collector_location') is not null
     or to_regclass('public.geo_br_municipality') is not null
     or to_regclass('public.geo_br_federative_unit') is not null then
    raise exception 'ROLLBACK CI-01A: objeto ainda existe';
  end if;
end
$chk$;

notify pgrst, 'reload schema';

commit;
"""


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def write(name, text):
    p = os.path.join(HERE, name)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return p


def main():
    ufs, mun = load()
    write("5407_create_geo_br_reference.sql", build_5407(ufs, mun))
    write("5408_create_collector_location.sql", build_5408())
    write("CI01A_PRE_readonly.sql", PRE)
    write("CI01A_POST_readonly.sql", build_post(mun))
    write("5902_validate_ci01a_collector_location.sql", VALIDATE)
    write("ROLLBACK_5407_5408.sql", ROLLBACK)
    steps = [("CI01A_PRE_readonly.sql", "gate"), ("5407_create_geo_br_reference.sql", "write"),
             ("5408_create_collector_location.sql", "write"), ("CI01A_POST_readonly.sql", "gate")]
    man = ["# CI-01A / 5407+5408 — referência IBGE e localização privada do colecionador (STD-005 §3, v1.4). passo|arquivo|sha256|modo"]
    for i, (n, m) in enumerate(steps, 1):
        man.append(f"{i}|{REL}{n}|{sha(os.path.join(HERE, n))}|{m}")
    write("CI01A_MANIFEST.txt", "\n".join(man) + "\n")
    val = ["# CI-01A / 5902 — validação em transação somente leitura (sentinela C1AOK). Modo write só porque o executor v1.4 aceita em gate/read apenas um SELECT único. passo|arquivo|sha256|modo",
           f"1|{REL}CI01A_POST_readonly.sql|{sha(os.path.join(HERE, 'CI01A_POST_readonly.sql'))}|gate",
           f"2|{REL}5902_validate_ci01a_collector_location.sql|{sha(os.path.join(HERE, '5902_validate_ci01a_collector_location.sql'))}|write"]
    write("CI01A_VALIDATION_MANIFEST.txt", "\n".join(val) + "\n")
    print("municipios", len(mun), "ufs", len(ufs), "dados_md5", data_md5(mun), "homonimos", _homonyms(mun))


if __name__ == "__main__":
    main()
