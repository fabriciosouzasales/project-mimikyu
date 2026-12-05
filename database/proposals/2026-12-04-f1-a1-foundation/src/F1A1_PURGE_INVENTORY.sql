/*
F1-A1 — ROTEIRO DE ELIMINAÇÃO (modelo). Elimina saídas e verificações de UM inventário e grava o
marco de reinício. Antes de executar: substituir os dois marcadores (inventário e motivo) por um
arquivo próprio, com sha256 no manifesto e autorização escrita citando o pedido. Nunca versionar o
arquivo preenchido (o id do inventário é dado pessoal).
Motivos: HOLDER_REQUEST | ACCOUNT_DELETION | OPERATOR_CORRECTION.
*/

begin;
set local lock_timeout = '10s';
select internal.f1_purge_inventory_history('<<INVENTORY_ID>>'::uuid, '<<REASON>>') as resultado;
commit;
