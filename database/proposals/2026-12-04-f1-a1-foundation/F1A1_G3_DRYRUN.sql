/*
F1-A1 — Gate 3, passo 2: DRY_RUN medido. Modo write do executor só por necessidade técnica (o gate
aceita um único SELECT e não permite elevar o limite de tempo); a transação é READ ONLY: qualquer
tentativa de gravação aborta com erro. statement_timeout elevado a 8 min SÓ nesta transação (SET
LOCAL), sem parâmetro global. Mesmo padrão de sentinela da 5899: PASS = erro com código F1G3K e
mensagem 'F1 G3 PASS …' (o executor sai com exit diferente de 0 de propósito); qualquer outra
mensagem = FAIL. Critérios: DRY_RUN_OK, paridade 0, inexplicadas 0, catálogo completo, identidade
limpa, duração < 6 min (360000 ms) e zero tuplas gravadas na transação.
*/

begin transaction isolation level read committed read only;
set local statement_timeout = '8min';

do $g3$
declare
  r      jsonb;
  t0     timestamptz := clock_timestamp();
  ms     numeric;
  writes bigint;
  ok     boolean;
begin
  r := internal.f1_capture('DRY_RUN');
  ms := round(extract(epoch from (clock_timestamp() - t0)) * 1000);
  select coalesce(sum(t.n_tup_ins + t.n_tup_upd + t.n_tup_del), 0) into writes from pg_catalog.pg_stat_xact_user_tables t;
  ok := (r ->> 'status') = 'DRY_RUN_OK'
        and coalesce((r ->> 'parity_divergent')::integer = 0, false)
        and coalesce((r ->> 'unexplained_changes')::integer = 0, false)
        and coalesce((r ->> 'variants')::integer = (select count(*) from public.card_variant), false)
        and coalesce((r ->> 'identity_clear')::boolean, false)
        and ms < 360000
        and writes = 0
        and pg_catalog.current_setting('transaction_read_only') = 'on';
  if ok then
    raise exception using errcode = 'F1G3K',
      message = 'F1 G3 PASS ms=' || ms || ' escritas=' || writes || ' resultado=' || r::text;
  end if;
  raise exception 'F1 G3 FAIL ms=% escritas=% resultado=%', ms, writes, r::text;
end;
$g3$;

rollback;
