/*
F1-A1 — G-TEST: ESTADO (um SELECT, modo gate, antes e depois de 5901/H3). Sem ids nem dados do
titular de teste: só contagens. Antes: identidade registrada, sem histórico F1 do inventário de teste.
Depois da limpeza: igual ao antes. As chaves não usam os nomes reservados do executor.
*/

select jsonb_build_object(
  'executor',               current_user,
  'uma_identidade_f1',      (select count(*) = 1 from public.v1_13_barrier_identity b where b.note = 'F1-A1 G-TEST'),
  'nenhuma_outra_identidade', not exists (select 1 from public.v1_13_barrier_identity b where b.note is distinct from 'F1-A1 G-TEST'),
  'barreira_continua_open', (select b.mode = 'OPEN' from public.v1_13_barrier_state b limit 1),
  'sem_historico_teste',    not exists (select 1 from internal.f1_physical_card_exit e join public.inventory i on i.id = e.inventory_id join public.v1_13_barrier_identity b on b.user_id = i.owner_user_id where b.note = 'F1-A1 G-TEST')
                            and not exists (select 1 from internal.f1_inventory_check k join public.inventory i on i.id = k.inventory_id join public.v1_13_barrier_identity b on b.user_id = i.owner_user_id where b.note = 'F1-A1 G-TEST'),
  'exemplares_teste',       (select count(*) from public.physical_card pc join public.inventory i on i.id = pc.inventory_id join public.v1_13_barrier_identity b on b.user_id = i.owner_user_id where b.note = 'F1-A1 G-TEST'),
  'saidas_total',           (select count(*) from internal.f1_physical_card_exit),
  'competencias_total',     (select count(*) from internal.f1_competence)
) as f1a1_gtest_state;
