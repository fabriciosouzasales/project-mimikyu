/*
F1-A1 — etapa 2: UMA captura controlada, chamada à mão entre 00:15 e 02:59 (Brasília), com o job
ainda desativado. Escreve: execução, referências do dia e verificações (ou só a execução, se a
rotina recusar). Idempotente: uma segunda chamada no mesmo dia devolve ALREADY_CAPTURED.
O servidor impõe statement_timeout = 2 min a toda sessão: elevado a 10 min só nesta transação (o
mesmo valor do job da 5406).
*/

begin;
set local statement_timeout = '10min';
select internal.f1_capture('RUN') as resultado;
commit;
