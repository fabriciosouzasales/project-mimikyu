/*
Cadastro geral / 5413 + 5414 — ROLLBACK A (interruptor; fora do manifesto; só com autorização expressa).
Remove SOMENTE o gatilho on_auth_user_created_platform: o cadastro volta a só handle_new_user. Não apaga nenhum
registro e não altera funções. Usar se o cadastro falhar depois da execução, ou se a web for revertida para uma
versão sem mês e ano.
Gerado por build_plat.py (não editar).
*/
begin;

set local lock_timeout = '5s';

drop trigger if exists on_auth_user_created_platform on auth.users;

commit;
