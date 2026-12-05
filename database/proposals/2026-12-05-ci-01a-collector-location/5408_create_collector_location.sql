/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5408 - collector_location + get/set/clear_my_collector_location
Versão......: 1.1 (2026-12-05, CI-01A-VALIDATION-01: CEP com formato válido ≠ CEP confirmado;
              1.0: CI-01A-IMPLEMENTATION-01, rodada A)
Status......: PROPOSTA — NÃO EXECUTADA. Executar só pelo executor (CI01A_MANIFEST.txt), com
              autorização expressa: PRE (gate) → 5407 → 5408 → POST (gate).
Autor.......: Fabrício Sales / Claude
Contrato....: docs/domain-modeling/connections/ci-01-collector-profile-contract.md (D-01, D-02, D-04, D-05)
Objetivo....: localização PRIVADA do colecionador (D-01: entidade própria, separada de user_profile).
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
              controle nem < > { } [ ] \ @. Grafia preservada (sem caixa forçada). Nomes iguais NÃO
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
================================================================
*/
begin;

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
    and neighborhood !~ '[[:cntrl:]<>{}\[\]\\@]'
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
     or v_nb ~ '[[:cntrl:]<>{}\[\]\\@]' then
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
