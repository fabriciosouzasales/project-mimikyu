/*
F1-A1 — G-TEST: REGISTRA a identidade de teste (modelo; nunca versionar preenchido). A conta é
criada pelo proprietário pelo cadastro normal do app, com e-mail de teste próprio, e recebe só cartas
de teste. Substituir o marcador pelo id dessa conta. Não altera o modo da barreira (continua OPEN).
Enquanto a identidade existir, gates de outros pacotes que exigem identidades_teste = 0 reprovam:
executar só na janela autorizada e desfazer com F1A1_GTEST_UNREGISTER.sql.
*/

begin;
set local lock_timeout = '3s';

do $pre$
begin
  if exists (select 1 from public.v1_13_barrier_identity) then
    raise exception 'PRECHECK G-TEST: já existe identidade TEST registrada';
  end if;
  if not exists (select 1 from public.inventory i where i.owner_user_id = '<<TEST_USER_ID>>'::uuid) then
    raise exception 'PRECHECK G-TEST: conta de teste sem inventário';
  end if;
  if (select count(*) from public.physical_card pc join public.inventory i on i.id = pc.inventory_id
      where i.owner_user_id = '<<TEST_USER_ID>>'::uuid) > 20 then
    raise exception 'PRECHECK G-TEST: inventário de teste com mais de 20 exemplares (não parece conta de teste)';
  end if;
end;
$pre$;

insert into public.v1_13_barrier_identity (user_id, note) values ('<<TEST_USER_ID>>'::uuid, 'F1-A1 G-TEST');

do $post$
begin
  if (select count(*) from public.v1_13_barrier_identity) <> 1
     or (select b.mode from public.v1_13_barrier_state b limit 1) <> 'OPEN' then
    raise exception 'POSTCHECK G-TEST: registro ou modo da barreira divergente';
  end if;
end;
$post$;

commit;
