/*
5418 — ROLLBACK (fora do manifesto; só com autorização expressa). Despublica os três documentos — só se ninguém
registrou aceite, ciência ou declaração; com registros, PARA sem alterar nada. Gerado por build_5418.py.
*/
begin;

set local lock_timeout = '5s';

do $rb$
begin
  if exists (select 1 from public.network_consent) or exists (select 1 from public.network_consent_event) then
    raise exception 'ROLLBACK 5418: há registros de adesão; nada foi alterado.';
  end if;
end
$rb$;

delete from public.network_consent_document d where d.version = '2026-12' and d.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION');

commit;
