/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5416 - Abre a regularização assistida de contas existentes de menores (5415)
Versão......: 1.0 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA). Gerada por build_5416.py (não editar).
Decisão.....: proprietário, 2026-12-07 — dispensado o parecer jurídico formal prévio; a regularização segue
              o procedimento operacional documentado (informação clara ao responsável, confirmação expressa,
              verificação razoável da condição de responsável, registro rastreável). Não há afirmação de
              revisão jurídica externa nem de conformidade certificada.
Escopo......: só platform_guardian_regularization_open() passa a devolver true. Cadastro de novos usuários,
              5414 (Rede, CEP, coleção pública), convites para menores de 12, revogação e demais funções:
              inalterados. Nenhum vínculo é registrado pela migration.
================================================================
*/
begin;

set local lock_timeout = '5s';

create or replace function public.platform_guardian_regularization_open()
returns boolean
language sql
immutable
set search_path = ''
as $fn$
  select true
$fn$;

notify pgrst, 'reload schema';

commit;
