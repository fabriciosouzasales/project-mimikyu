/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Arquivo.....: 5428_create_sanctions_and_appeals.sql — CI-03c-2b: sanções, suspensão individual e recursos (Rede)
Versão......: 1.2 (2026-12-14, CI-03c-2b-IMPLEMENTATION-01 + AUDIT-CORRECTION-01 + AUDIT-CORRECTION-02; PROPOSTA, NÃO EXECUTADA)
Depende de..: 5409, 5414, 5422–5427 (homologadas no LIVE). Os arquivos dessas migrations não mudam; treze FUNÇÕES
              delas são substituídas aqui por create or replace controlado (corpo homologado conferido antes; mesma
              assinatura, mesmo retorno, mesma ACL; texto = definição canônica + patches fixados no gerador):
                network_status_for (5409)            restrição individual vigente → estado RESTRICTED (ativo/pausado),
                                                     pendência NETWORK_RESTRICTED (nem ativa nem retoma) e bloco
                                                     'restriction'; o estado de quem lê para as demais portas
                network_eligible_participants (5422) quem está restrito não aparece como candidato a ninguém
                network_request_status (5426)        pendências ENVIADAS por quem está restrito ficam ocultas ao
                                                     destinatário, sem cancelamento (DR10)
                network_report_purge (5427)          não apaga caso no prazo de recurso, com recurso pendente ou com
                                                     preservação excepcional vigente (A4)
                moderation_whoami, moderation_list_cases, moderation_get_case, moderation_start_review,
                moderation_set_priority, moderation_get_evidence, moderation_reveal_reporter, moderation_add_note,
                moderation_close_case (5427)         conflito de interesses (DR8): parte do caso não vê nem age;
                                                     revisor elegível consulta evidência do caso em revisão; encerrar
                                                     sem ação levanta a cautelar do caso; whoami informa o papel de revisor
              e duas RESTRIÇÕES homologadas são ampliadas (valores anteriores preservados):
                chk_network_case_closed (5427)          close_reason passa a aceitar 'ACTION'
                chk_network_consent_event_reason (5409) reason passa a aceitar 'MODERATION' (revogação por encerramento
                                                        compulsório, distinta da saída voluntária 'LEAVE')
Correção....: CI-03c-2b-AUDIT-CORRECTION-01 (v1.1):
                A1 categoria vinculada às denúncias do caso e regra coerente com a categoria (catálogo com categorias);
                   reenquadramento só fundamentado, com evidência consultada por quem decide, e registrado
                A2 encerramento ADMINISTRATIVO próprio (mesmos efeitos da saída LEFT, revogação 'MODERATION'), marca
                   do encerramento na decisão e no estado ('left_by_moderation'); reversão nunca restaura nada
                A3 fundamentação INTERNA (completa, só moderação autorizada) separada da COMUNICADA (validada no
                   servidor: sem identificadores, apelidos de denunciantes, nem reprodução de evidências ou relatos —
                   qualquer sequência de 12 caracteres normalizados, AUDIT-CORRECTION-02)
                A4 metas em dias úteis (America/Sao_Paulo, fins de semana e feriados nacionais do calendário
                   network_business_holiday); a meta é administrativa e não muda nada sozinha
Decisões....: DR1–DR10 e A1–A4 (proprietário, depois da auditoria independente do parecer CI-03c-2b-DISCOVERY-01).
              network_connection_suspended continua sendo só a suspensão GLOBAL da Rede (não é tocada).
Objetos.....:
  tabelas privadas (RLS ligada, nenhuma política, nenhum privilégio):
    network_rule              catálogo de regras (código estável + versão + referência aos Termos §10.1); 8 códigos
    network_reviewer          autorização de REVISÃO (só para moderadores; concedida por administrador, nunca a si mesmo)
    network_decision          decisão administrativa IMUTÁVEL (fatos registrados); vigência pelo tempo
    network_decision_event    eventos que mudam o EFEITO (anulação, redução, levantamento, substituição, retorno)
    network_appeal            um recurso por decisão, até 15 dias
    network_return_request    pedido de retorno depois de encerramento compulsório (a partir de 12 meses)
    network_moderation_notice avisos privados ao afetado
    network_evidence_hold     preservação excepcional de evidências (finalidade, justificativa, responsável, prazo)
    network_sanction_audit    trilha administrativa da 2b (só inclusão)
  internas (sem EXECUTE para anon/authenticated) e públicas (SECURITY DEFINER, search_path vazio, só authenticated):
    ver as definições abaixo.
Vigência....: restrição = decisão não advertência com starts_at <= agora < fim efetivo, em que fim efetivo =
              menor entre ends_at (null = encerramento, sem fim) e o efeito dos eventos. Expira pelo relógio: nenhuma
              tarefa agendada ativa, encerra ou restaura nada. O estado persistido de participação NÃO muda (salvo o
              encerramento compulsório, que reaproveita a saída homologada 'LEAVE' — DR2).
Revisão.....: suspensões, cautelares e encerramentos exigem revisor elegível (diferente do decisor e fora das partes)
              no momento da decisão (DR3, A1). Revisões só por revisor elegível.
Retenção....: decisões e registros: 24 meses depois do fim efetivo da medida (encerramento: enquanto vigente); conta
              excluída: no máximo 24 meses da decisão, sem identidade. Purga diária ('network-sanctions-daily-purge',
              04h25 UTC). Evidências: 180 dias do caso (5427), salvo prazo de recurso, recurso pendente ou preservação
              excepcional limitada (até 2 × 90 dias por caso). Prazos sujeitos à validação jurídica (DR6).
Concorrência: travas por caso ('ci03c2b-case:'), por pessoa afetada ('ci03c2b-subject:') e por decisão
              ('ci03c2b-decision:'), nessa ordem.
================================================================
*/
begin;

set local lock_timeout = '5s';

do $pre$
begin
  if to_regclass('public.network_case') is null or to_regclass('public.network_report_evidence') is null
     or to_regclass('public.network_moderator') is null or to_regclass('public.network_block') is null
     or to_regprocedure('public.network_apply(uuid, text)') is null then
    raise exception 'PRECHECK 5428: fundação 5409/5426/5427 ausente';
  end if;
  if to_regclass('public.network_decision') is not null or to_regclass('public.network_rule') is not null
     or to_regclass('public.network_business_holiday') is not null
     or exists (select 1 from cron.job j where j.jobname = 'network-sanctions-daily-purge') then
    raise exception 'PRECHECK 5428: já aplicada';
  end if;
  -- Só substitui os corpos HOMOLOGADOS vigentes.
  if (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.network_status_for(uuid)'::regprocedure) <> '9cc82af806f368810421affe26d0c3c3'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.network_eligible_participants()'::regprocedure) <> 'e7aa8db3fb1ced70d5e19cd6a1d1d5a0'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p
          where p.oid = 'public.network_request_status(public.network_connection_request, uuid)'::regprocedure) <> 'ab60975293b2e030c96b87c4409433e4'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.network_report_purge()'::regprocedure) <> 'ba6c69d810bf790af321e59735c17b95'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_whoami()'::regprocedure) <> '2a47d7b9b1217b2d57995db4354daa5a'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_list_cases(text, integer, integer)'::regprocedure) <> '9e589d17f7aec55eb2c0a2f0e19d14a6'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_get_case(uuid, text)'::regprocedure) <> 'bbdd3c543ad8c9f651e966038609d096'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_start_review(uuid, text)'::regprocedure) <> 'ea0068000b2278ecabc1736810b3babf'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_set_priority(uuid, text, text)'::regprocedure) <> 'eac4f2b56818f2cb4a1195c172e062aa'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_get_evidence(uuid, uuid, text)'::regprocedure) <> 'd687ea9876a83214f0f61954b2c77cc8'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_reveal_reporter(uuid, uuid, text)'::regprocedure) <> '349ed4e3754aabe2e0aabf915fd6ad5e'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_add_note(uuid, text)'::regprocedure) <> '4c70f1fe71a1656d91d81fc1a5f28412'
     or (select md5(p.prosrc) from pg_catalog.pg_proc p where p.oid = 'public.moderation_close_case(uuid, text)'::regprocedure) <> 'e2ec958e5ef764a4c86af42ca6b3f53b' then
    raise exception 'PRECHECK 5428: corpo homologado divergente — RECUSAR';
  end if;
  if public.network_discovery_open() or public.network_conversations_open() or public.network_connection_suspended() then
    raise exception 'PRECHECK 5428: descoberta ou conversas abertas, ou suspensão global ligada — RECUSAR';
  end if;
end
$pre$;

-- ---------------------------------------------------------------- tabelas privadas
-- Catálogo estável (DR9): o código não muda de sentido; nova redação dos Termos = nova versão, a anterior fica.
create table public.network_rule (
  code       text        not null,
  version    text        not null,
  terms_ref  text        not null,
  title      text        not null,
  summary    text        not null,
  categories text[]      not null,
  active     boolean     not null default true,
  created_at timestamptz not null default clock_timestamp(),
  constraint pk_network_rule primary key (code, version),
  -- A1: categorias de denúncia que a regra pode enquadrar (vínculo verificável categoria → regra).
  constraint chk_network_rule_categories check (cardinality(categories) between 1 and 6
                                                and categories <@ array['HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM', 'PERSONAL_DATA', 'OTHER']::text[]),
  constraint chk_network_rule_code check (code ~ '^[A-Z][A-Z_]{2,39}$'),
  constraint chk_network_rule_version check (version ~ '^[0-9]{4}-[0-9]{2}$'),
  constraint chk_network_rule_text check (char_length(btrim(title)) between 3 and 120
                                          and char_length(btrim(summary)) between 10 and 400
                                          and char_length(btrim(terms_ref)) between 3 and 40)
);

create table public.network_reviewer (
  user_id    uuid        not null,
  granted_by uuid        null,
  granted_at timestamptz not null default clock_timestamp(),
  constraint pk_network_reviewer primary key (user_id),
  -- Revisor é sempre moderador: revogar a moderação revoga a revisão.
  constraint fk_network_reviewer_moderator foreign key (user_id)
    references public.network_moderator (user_id) on update restrict on delete cascade,
  constraint fk_network_reviewer_granted_by foreign key (granted_by)
    references auth.users (id) on update restrict on delete set null
);

create table public.network_decision (
  id            uuid        not null default gen_random_uuid(),
  subject_id    uuid        null,
  case_id       uuid        not null,
  decision_key  uuid        not null,
  kind          text        not null,
  category      text        not null,
  rule_code     text        not null,
  rule_version  text        not null,
  rationale     text        not null,
  public_rationale text     not null,
  case_categories  text[]   not null,
  reclassification text     null,
  participation_left_at timestamptz null,
  decided_by    uuid        null,
  decided_at    timestamptz not null default clock_timestamp(),
  starts_at     timestamptz not null,
  ends_at       timestamptz null,
  constraint pk_network_decision primary key (id),
  constraint fk_network_decision_subject foreign key (subject_id)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_decision_decided_by foreign key (decided_by)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_decision_rule foreign key (rule_code, rule_version)
    references public.network_rule (code, version) on update restrict on delete restrict,
  constraint uq_network_decision_key unique (case_id, decision_key),
  constraint chk_network_decision_kind check (kind in ('WARNING', 'PRECAUTION', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION')),
  constraint chk_network_decision_category check (category in ('HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM',
                                                               'PERSONAL_DATA', 'OTHER')),
  -- A3: fundamentação INTERNA (completa; só moderação autorizada) e COMUNICADA (o que a pessoa afetada recebe).
  constraint chk_network_decision_rationale check (char_length(btrim(rationale)) between 30 and 1000
                                                   and char_length(btrim(public_rationale)) between 30 and 1000),
  -- A1: categoria das denúncias do caso (instantâneo) ou reenquadramento fundamentado; cautelar nunca reenquadra.
  constraint chk_network_decision_reclassification check ((reclassification is null) = (category = any (case_categories))
                                                          and (reclassification is null or char_length(btrim(reclassification)) between 30 and 1000)
                                                          and (kind <> 'PRECAUTION' or reclassification is null)),
  -- A2: só o encerramento registra a saída administrativa que provocou.
  constraint chk_network_decision_left check (kind = 'TERMINATION' or participation_left_at is null),
  -- Vigência fixa por tipo: advertência sem duração; suspensões exatas; cautelar até 7 dias; encerramento sem fim.
  constraint chk_network_decision_term check (
    (kind = 'WARNING' and ends_at = starts_at)
    or (kind = 'SUSPENSION_7' and ends_at = starts_at + interval '7 days')
    or (kind = 'SUSPENSION_30' and ends_at = starts_at + interval '30 days')
    or (kind = 'PRECAUTION' and ends_at > starts_at and ends_at <= starts_at + interval '7 days')
    or (kind = 'TERMINATION' and ends_at is null)),
  constraint chk_network_decision_precaution check (kind <> 'PRECAUTION' or category in ('HARASSMENT', 'FRAUD', 'PERSONAL_DATA'))
);
-- Uma cautelar por caso (DR5: sem cadeia de cautelares no mesmo caso).
create unique index uq_network_decision_precaution_case on public.network_decision (case_id) where kind = 'PRECAUTION';
create index ix_network_decision_subject on public.network_decision (subject_id, starts_at desc);
create index ix_network_decision_case on public.network_decision (case_id);

create table public.network_decision_event (
  id             bigint      generated always as identity,
  decision_id    uuid        not null,
  kind           text        not null,
  reduced_to     text        null,
  effect_ends_at timestamptz not null,
  actor_id       uuid        null,
  rationale      text        not null,
  created_at     timestamptz not null default clock_timestamp(),
  constraint pk_network_decision_event primary key (id),
  constraint fk_network_decision_event_decision foreign key (decision_id)
    references public.network_decision (id) on update restrict on delete cascade,
  constraint fk_network_decision_event_actor foreign key (actor_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_decision_event_kind check (kind in ('ANNULLED', 'REDUCED', 'LIFTED', 'SUPERSEDED',
                                                             'RETURN_GRANTED', 'PRECAUTION_MAINTAINED')),
  constraint chk_network_decision_event_reduced check ((kind = 'REDUCED') = (reduced_to is not null)
                                                       and (reduced_to is null or reduced_to in ('WARNING', 'SUSPENSION_7', 'SUSPENSION_30'))),
  constraint chk_network_decision_event_rationale check (char_length(btrim(rationale)) between 10 and 1000)
);
create index ix_network_decision_event_decision on public.network_decision_event (decision_id);

create table public.network_appeal (
  id               uuid        not null default gen_random_uuid(),
  decision_id      uuid        not null,
  appellant_id     uuid        null,
  statement        text        not null,
  filed_at         timestamptz not null default clock_timestamp(),
  status           text        not null default 'PENDING',
  reduced_to       text        null,
  reviewer_id      uuid        null,
  review_rationale text        null,
  public_rationale text        null,
  reviewed_at      timestamptz null,
  constraint pk_network_appeal primary key (id),
  constraint uq_network_appeal_decision unique (decision_id),
  constraint fk_network_appeal_decision foreign key (decision_id)
    references public.network_decision (id) on update restrict on delete cascade,
  constraint fk_network_appeal_appellant foreign key (appellant_id)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_appeal_reviewer foreign key (reviewer_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_appeal_statement check (char_length(btrim(statement)) between 20 and 1000),
  constraint chk_network_appeal_status check (status in ('PENDING', 'UPHELD', 'REDUCED', 'ANNULLED')
                                              and (status = 'PENDING') = (reviewed_at is null)
                                              and (status = 'PENDING') = (review_rationale is null)
                                              and (status = 'PENDING') = (public_rationale is null)
                                              and (status = 'REDUCED') = (reduced_to is not null)),
  constraint chk_network_appeal_review check ((review_rationale is null or char_length(btrim(review_rationale)) between 30 and 1000)
                                             and (public_rationale is null or char_length(btrim(public_rationale)) between 30 and 1000))
);
create index ix_network_appeal_pending on public.network_appeal (filed_at) where status = 'PENDING';

create table public.network_return_request (
  id               uuid        not null default gen_random_uuid(),
  decision_id      uuid        not null,
  requester_id     uuid        null,
  statement        text        not null,
  filed_at         timestamptz not null default clock_timestamp(),
  status           text        not null default 'PENDING',
  reviewer_id      uuid        null,
  review_rationale text        null,
  public_rationale text        null,
  reviewed_at      timestamptz null,
  constraint pk_network_return_request primary key (id),
  constraint fk_network_return_request_decision foreign key (decision_id)
    references public.network_decision (id) on update restrict on delete cascade,
  constraint fk_network_return_request_requester foreign key (requester_id)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_return_request_reviewer foreign key (reviewer_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_return_request_statement check (char_length(btrim(statement)) between 20 and 1000),
  constraint chk_network_return_request_status check (status in ('PENDING', 'GRANTED', 'DENIED')
                                                       and (status = 'PENDING') = (reviewed_at is null)
                                                       and (status = 'PENDING') = (review_rationale is null)
                                                       and (status = 'PENDING') = (public_rationale is null)),
  constraint chk_network_return_request_review check ((review_rationale is null or char_length(btrim(review_rationale)) between 30 and 1000)
                                                      and (public_rationale is null or char_length(btrim(public_rationale)) between 30 and 1000))
);
create unique index uq_network_return_request_pending on public.network_return_request (decision_id) where status = 'PENDING';

create table public.network_moderation_notice (
  id           uuid        not null default gen_random_uuid(),
  recipient_id uuid        not null,
  decision_id  uuid        not null,
  kind         text        not null,
  created_at   timestamptz not null default clock_timestamp(),
  read_at      timestamptz null,
  constraint pk_network_moderation_notice primary key (id),
  constraint fk_network_moderation_notice_recipient foreign key (recipient_id)
    references auth.users (id) on update restrict on delete cascade,
  constraint fk_network_moderation_notice_decision foreign key (decision_id)
    references public.network_decision (id) on update restrict on delete cascade,
  constraint chk_network_moderation_notice_kind check (kind in ('DECISION', 'PRECAUTION_LIFTED', 'APPEAL_RESULT',
                                                                'RETURN_RESULT'))
);
create index ix_network_moderation_notice_recipient on public.network_moderation_notice (recipient_id, created_at desc);

create table public.network_evidence_hold (
  id            uuid        not null default gen_random_uuid(),
  case_id       uuid        not null,
  purpose       text        not null,
  justification text        not null,
  created_by    uuid        null,
  created_at    timestamptz not null default clock_timestamp(),
  review_at     timestamptz not null,
  released_at   timestamptz null,
  released_by   uuid        null,
  constraint pk_network_evidence_hold primary key (id),
  constraint fk_network_evidence_hold_case foreign key (case_id)
    references public.network_case (id) on update restrict on delete cascade,
  constraint fk_network_evidence_hold_created_by foreign key (created_by)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_evidence_hold_released_by foreign key (released_by)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_evidence_hold_purpose check (purpose in ('APPEAL_REVIEW', 'LEGAL_OBLIGATION', 'SAFETY_INVESTIGATION')),
  constraint chk_network_evidence_hold_justification check (char_length(btrim(justification)) between 30 and 1000),
  -- Prazo de reavaliação: no máximo 90 dias; nunca indefinido (A4).
  constraint chk_network_evidence_hold_term check (review_at > created_at and review_at <= created_at + interval '90 days')
);
create index ix_network_evidence_hold_case on public.network_evidence_hold (case_id);

create table public.network_sanction_audit (
  id            bigint      generated always as identity,
  actor_id      uuid        null,
  subject_id    uuid        null,
  case_id       uuid        null,
  decision_id   uuid        null,
  action        text        not null,
  justification text        not null,
  created_at    timestamptz not null default clock_timestamp(),
  constraint pk_network_sanction_audit primary key (id),
  constraint fk_network_sanction_audit_actor foreign key (actor_id)
    references auth.users (id) on update restrict on delete set null,
  constraint fk_network_sanction_audit_subject foreign key (subject_id)
    references auth.users (id) on update restrict on delete set null,
  constraint chk_network_sanction_audit_action check (action in ('REVIEWER_GRANT', 'REVIEWER_REVOKE', 'DECISION',
                                                                 'PRECAUTION_REVIEW', 'APPEAL_REVIEW', 'RETURN_REVIEW',
                                                                 'EVIDENCE_HOLD', 'EVIDENCE_HOLD_RELEASE')),
  constraint chk_network_sanction_audit_justification check (char_length(btrim(justification)) between 10 and 1000)
);
create index ix_network_sanction_audit_created on public.network_sanction_audit (created_at);

-- A4: calendário operacional de dias não úteis (feriados nacionais e Carnaval/Corpus Christi como pontos facultativos
-- adotados pela operação). Só para METAS administrativas; muda por migration; fora do calendário, só fins de semana.
create table public.network_business_holiday (
  day   date not null,
  label text not null,
  constraint pk_network_business_holiday primary key (day),
  constraint chk_network_business_holiday_label check (char_length(btrim(label)) between 3 and 80)
);

comment on table public.network_decision is
  'CI-03c-2b (5428): decisão administrativa da Rede, imutável; o efeito muda só por network_decision_event. Privada.';
comment on table public.network_appeal is
  'CI-03c-2b (5428): um recurso por decisão, até 15 dias; revisor diferente do decisor e fora das partes. Privada.';

alter table public.network_rule enable row level security;
alter table public.network_reviewer enable row level security;
alter table public.network_decision enable row level security;
alter table public.network_decision_event enable row level security;
alter table public.network_appeal enable row level security;
alter table public.network_return_request enable row level security;
alter table public.network_moderation_notice enable row level security;
alter table public.network_evidence_hold enable row level security;
alter table public.network_sanction_audit enable row level security;
alter table public.network_business_holiday enable row level security;
revoke all on table public.network_rule from public, anon, authenticated;
revoke all on table public.network_reviewer from public, anon, authenticated;
revoke all on table public.network_decision from public, anon, authenticated;
revoke all on table public.network_decision_event from public, anon, authenticated;
revoke all on table public.network_appeal from public, anon, authenticated;
revoke all on table public.network_return_request from public, anon, authenticated;
revoke all on table public.network_moderation_notice from public, anon, authenticated;
revoke all on table public.network_evidence_hold from public, anon, authenticated;
revoke all on table public.network_sanction_audit from public, anon, authenticated;
revoke all on table public.network_business_holiday from public, anon, authenticated;

-- ---------------------------------------------------------------- ampliação controlada da 5427
-- O encerramento de caso passa a aceitar 'ACTION' (decisão definitiva registrada). Os valores anteriores continuam.
alter table public.network_case drop constraint chk_network_case_closed;
alter table public.network_case add constraint chk_network_case_closed check ((status = 'CLOSED') = (closed_at is not null)
                                            and (status = 'CLOSED') = (close_reason is not null)
                                            and (close_reason is null or close_reason in ('NO_ACTION', 'EXPIRED', 'ACTION')));

-- ---------------------------------------------------------------- ampliação controlada da 5409 (A2)
-- A revogação de autorizações por encerramento COMPULSÓRIO fica registrada como 'MODERATION', nunca como saída
-- voluntária ('LEAVE'). Os valores anteriores continuam.
alter table public.network_consent_event drop constraint chk_network_consent_event_reason;
alter table public.network_consent_event add constraint chk_network_consent_event_reason check (reason in ('USER', 'LEAVE', 'MODERATION'));

-- ---------------------------------------------------------------- catálogo de regras (DR9; Termos §10.1, rascunho)
insert into public.network_rule (code, version, terms_ref, title, summary, categories) values
  ('FALSE_INFORMATION', '2026-12', '§10.1 (a)', 'Informações falsas', 'Fornecer informações falsas, inclusive sobre idade ou localização.', array['FRAUD', 'OTHER']),
  ('IMPERSONATION', '2026-12', '§10.1 (b)', 'Falsa identidade', 'Passar-se por outra pessoa ou pelo MMKYU.', array['FRAUD', 'OTHER']),
  ('HARASSMENT_THREAT', '2026-12', '§10.1 (c)', 'Assédio, ameaça ou discriminação', 'Assediar, ameaçar, intimidar ou discriminar outros participantes.', array['HARASSMENT', 'OFFENSIVE']),
  ('DECEPTION_FRAUD', '2026-12', '§10.1 (c)', 'Fraude ou engano', 'Enganar outros participantes, aplicar golpe ou tentar fraudar uma troca.', array['FRAUD']),
  ('SPAM_COMMERCIAL', '2026-12', '§10.1 (d)', 'Spam ou uso comercial', 'Usar a Rede para spam, publicidade, vendas ou atividades ilegais.', array['SPAM', 'OTHER']),
  ('PRIVACY_INTRUSION', '2026-12', '§10.1 (e)', 'Dados pessoais de terceiros', 'Buscar ou expor localização, identidade ou dados de outros participantes por meios não previstos.', array['PERSONAL_DATA']),
  ('SECURITY_INTERFERENCE', '2026-12', '§10.1 (f)', 'Interferência na segurança', 'Interferir no funcionamento ou na segurança do MMKYU.', array['OTHER']),
  ('CONVERSATION_MISUSE', '2026-12', '§10.1 (g)', 'Uso indevido das conversas', 'Usar as conversas para assédio, golpes, pedidos insistentes de dados, propaganda ou mensagens repetidas.', array['HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM', 'PERSONAL_DATA']);

-- ---------------------------------------------------------------- calendário de dias não úteis (A4; 2026–2028)
insert into public.network_business_holiday (day, label) values
  ('2026-01-01', 'Confraternização Universal'),
  ('2026-02-16', 'Carnaval (ponto facultativo)'),
  ('2026-02-17', 'Carnaval (ponto facultativo)'),
  ('2026-04-03', 'Paixão de Cristo'),
  ('2026-04-21', 'Tiradentes'),
  ('2026-05-01', 'Dia do Trabalho'),
  ('2026-06-04', 'Corpus Christi (ponto facultativo)'),
  ('2026-09-07', 'Independência do Brasil'),
  ('2026-10-12', 'Nossa Senhora Aparecida'),
  ('2026-11-02', 'Finados'),
  ('2026-11-15', 'Proclamação da República'),
  ('2026-11-20', 'Dia Nacional de Zumbi e da Consciência Negra'),
  ('2026-12-25', 'Natal'),
  ('2027-01-01', 'Confraternização Universal'),
  ('2027-02-08', 'Carnaval (ponto facultativo)'),
  ('2027-02-09', 'Carnaval (ponto facultativo)'),
  ('2027-03-26', 'Paixão de Cristo'),
  ('2027-04-21', 'Tiradentes'),
  ('2027-05-01', 'Dia do Trabalho'),
  ('2027-05-27', 'Corpus Christi (ponto facultativo)'),
  ('2027-09-07', 'Independência do Brasil'),
  ('2027-10-12', 'Nossa Senhora Aparecida'),
  ('2027-11-02', 'Finados'),
  ('2027-11-15', 'Proclamação da República'),
  ('2027-11-20', 'Dia Nacional de Zumbi e da Consciência Negra'),
  ('2027-12-25', 'Natal'),
  ('2028-01-01', 'Confraternização Universal'),
  ('2028-02-28', 'Carnaval (ponto facultativo)'),
  ('2028-02-29', 'Carnaval (ponto facultativo)'),
  ('2028-04-14', 'Paixão de Cristo'),
  ('2028-04-21', 'Tiradentes'),
  ('2028-05-01', 'Dia do Trabalho'),
  ('2028-06-15', 'Corpus Christi (ponto facultativo)'),
  ('2028-09-07', 'Independência do Brasil'),
  ('2028-10-12', 'Nossa Senhora Aparecida'),
  ('2028-11-02', 'Finados'),
  ('2028-11-15', 'Proclamação da República'),
  ('2028-11-20', 'Dia Nacional de Zumbi e da Consciência Negra'),
  ('2028-12-25', 'Natal');

-- ---------------------------------------------------------------- internas
-- Só inclusão: nada muda depois de gravado, salvo as colunas de identidade listadas, que só podem virar null (exclusão
-- de conta, FK SET NULL). Defesa em profundidade: nenhuma função atualiza essas tabelas.
create function public.network_append_only_guard()
returns trigger
language plpgsql
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_old jsonb := to_jsonb(old);
  v_new jsonb := to_jsonb(new);
  v_col text;
begin
  if (v_new - tg_argv) is distinct from (v_old - tg_argv) then
    raise exception 'APPEND_ONLY' using errcode = '55000';
  end if;
  foreach v_col in array tg_argv loop
    if v_new ->> v_col is not null and v_new ->> v_col is distinct from v_old ->> v_col then
      raise exception 'APPEND_ONLY' using errcode = '55000';
    end if;
  end loop;
  return new;
end
$fn$;

create trigger trg_network_decision_append_only before update on public.network_decision
  for each row execute function public.network_append_only_guard('subject_id', 'decided_by');
create trigger trg_network_decision_event_append_only before update on public.network_decision_event
  for each row execute function public.network_append_only_guard('actor_id');
create trigger trg_network_sanction_audit_append_only before update on public.network_sanction_audit
  for each row execute function public.network_append_only_guard('actor_id', 'subject_id');

-- Fim EFETIVO de uma decisão: o menor entre o fim registrado (null = sem fim) e o efeito dos eventos.
create function public.network_decision_end(p_decision uuid)
returns timestamptz
language sql
stable
set search_path = ''
as $fn$
  select least(coalesce(d.ends_at, 'infinity'::timestamptz),
               coalesce((select min(e.effect_ends_at) from public.network_decision_event e where e.decision_id = d.id),
                        'infinity'::timestamptz))
    from public.network_decision d where d.id = p_decision
$fn$;

-- Tipo EFETIVO (a redução por recurso vale; o fato original continua registrado na decisão).
create function public.network_decision_kind(p_decision uuid)
returns text
language sql
stable
set search_path = ''
as $fn$
  select coalesce((select e.reduced_to from public.network_decision_event e
                    where e.decision_id = d.id and e.kind = 'REDUCED' order by e.id desc limit 1), d.kind)
    from public.network_decision d where d.id = p_decision
$fn$;

-- MECANISMO CANÔNICO da restrição individual: decisões não advertência já iniciadas e ainda não terminadas. Cada decisão
-- conta por si (A3); anulada, reduzida, levantada ou substituída deixa de restringir no fim efetivo. Devolve null sem
-- restrição; com restrição, o tipo predominante (encerramento > suspensão > cautelar) e o fim (null = sem fim).
create function public.network_restriction_info(p_uid uuid)
returns jsonb
language sql
stable
set search_path = ''
as $fn$
  select case when count(*) = 0 then null
              else jsonb_build_object(
                     'kind', case when bool_or(x.eff_end = 'infinity'::timestamptz) then 'TERMINATION'
                                  when bool_or(x.eff_kind in ('SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION')) then 'SUSPENSION'
                                  else 'PRECAUTION' end,
                     'ends_at', case when bool_or(x.eff_end = 'infinity'::timestamptz) then null else max(x.eff_end) end)
         end
    from (select public.network_decision_kind(d.id) as eff_kind, public.network_decision_end(d.id) as eff_end
            from public.network_decision d
           where p_uid is not null and d.subject_id = p_uid and d.kind <> 'WARNING'
             and d.starts_at <= pg_catalog.clock_timestamp()) x
   where x.eff_end > pg_catalog.clock_timestamp()
$fn$;

create function public.network_restriction_active(p_uid uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select public.network_restriction_info(p_uid) is not null
$fn$;

-- Conflito de interesses (DR8): denunciado, denunciante ou pessoa afetada por decisão do caso.
create function public.network_moderation_conflict(p_uid uuid, p_case uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select p_uid is not null and p_case is not null and (
           exists (select 1 from public.network_case c where c.id = p_case and c.reported_id = p_uid)
           or exists (select 1 from public.network_report r where r.case_id = p_case and r.reporter_id = p_uid)
           or exists (select 1 from public.network_decision d where d.case_id = p_case and d.subject_id = p_uid))
$fn$;

-- Revisor elegível (DR3, A1): autorização de revisão, pessoa diferente do decisor e fora das partes do caso.
create function public.network_reviewer_eligible(p_reviewer uuid, p_case uuid, p_decider uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select p_reviewer is not null
     and exists (select 1 from public.network_reviewer v where v.user_id = p_reviewer)
     and p_reviewer is distinct from p_decider
     and not public.network_moderation_conflict(p_reviewer, p_case)
$fn$;

-- Revisor elegível com revisão PENDENTE neste caso (recurso pendente ou cautelar vigente sem reavaliação): pode consultar
-- a evidência do caso mesmo encerrado (moderation_get_evidence substituída).
create function public.network_review_access(p_case uuid, p_uid uuid)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select exists (
    select 1 from public.network_decision d
     where d.case_id = p_case
       and public.network_reviewer_eligible(p_uid, p_case, d.decided_by)
       and (exists (select 1 from public.network_appeal a where a.decision_id = d.id and a.status = 'PENDING')
            or (d.kind = 'PRECAUTION' and public.network_decision_end(d.id) > pg_catalog.clock_timestamp()
                and not exists (select 1 from public.network_decision_event e
                                 where e.decision_id = d.id
                                   and e.kind in ('PRECAUTION_MAINTAINED', 'LIFTED', 'SUPERSEDED', 'ANNULLED')))))
$fn$;

-- Preservação das evidências (A4): prazo de recurso aberto, recurso pendente ou preservação excepcional vigente.
create function public.network_case_preserved(p_case uuid, p_at timestamptz)
returns boolean
language sql
stable
set search_path = ''
as $fn$
  select exists (select 1 from public.network_decision d
                  where d.case_id = p_case
                    and ((p_at < d.decided_at + interval '15 days'
                          and not exists (select 1 from public.network_appeal a where a.decision_id = d.id))
                         or exists (select 1 from public.network_appeal a where a.decision_id = d.id and a.status = 'PENDING')))
      or exists (select 1 from public.network_evidence_hold h
                  where h.case_id = p_case and h.released_at is null and h.review_at > p_at)
$fn$;

create function public.network_sanction_notify(p_recipient uuid, p_decision uuid, p_kind text)
returns void
language sql
volatile
set search_path = ''
as $fn$
  insert into public.network_moderation_notice (recipient_id, decision_id, kind)
  select p_recipient, p_decision, p_kind where p_recipient is not null
$fn$;

create function public.network_sanction_log(p_actor uuid, p_subject uuid, p_case uuid, p_decision uuid, p_action text, p_justification text)
returns void
language sql
volatile
set search_path = ''
as $fn$
  insert into public.network_sanction_audit (actor_id, subject_id, case_id, decision_id, action, justification)
  values (p_actor, p_subject, p_case, p_decision, p_action, btrim(p_justification))
$fn$;

-- Levanta a cautelar vigente de um caso (encerramento sem ação) e avisa a pessoa afetada.
create function public.network_decision_lift_precautions(p_case uuid, p_actor uuid, p_reason text)
returns void
language sql
volatile
set search_path = ''
as $fn$
  with lifted as (
    insert into public.network_decision_event (decision_id, kind, effect_ends_at, actor_id, rationale)
    select d.id, 'LIFTED', pg_catalog.clock_timestamp(), p_actor, btrim(p_reason)
      from public.network_decision d
     where d.case_id = p_case and d.kind = 'PRECAUTION'
       and public.network_decision_end(d.id) > pg_catalog.clock_timestamp()
    returning decision_id
  )
  insert into public.network_moderation_notice (recipient_id, decision_id, kind)
  select d.subject_id, d.id, 'PRECAUTION_LIFTED'
    from public.network_decision d join lifted l on l.decision_id = d.id
   where d.subject_id is not null
$fn$;

-- Retenção (DR6, sujeita à validação jurídica): decisões (com eventos, recursos, retornos e avisos) saem 24 meses depois
-- do fim efetivo; encerramento vigente fica enquanto vigente; sem identidade (conta excluída), no máximo 24 meses da
-- decisão. Auditoria: 24 meses. Preservações encerradas: 24 meses.
create function public.network_sanction_purge()
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_now   timestamptz := pg_catalog.clock_timestamp();
  v_dec   integer;
  v_audit integer;
  v_holds integer;
begin
  delete from public.network_decision d
   where public.network_decision_end(d.id) < v_now - interval '24 months'
      or (d.subject_id is null and d.decided_at < v_now - interval '24 months');
  get diagnostics v_dec = row_count;
  delete from public.network_sanction_audit a where a.created_at < v_now - interval '24 months';
  get diagnostics v_audit = row_count;
  delete from public.network_evidence_hold h where coalesce(h.released_at, h.review_at) < v_now - interval '24 months';
  get diagnostics v_holds = row_count;
  return jsonb_build_object('decisions_deleted', v_dec, 'audit_deleted', v_audit, 'holds_deleted', v_holds);
end
$fn$;

-- A4: fim do prazo de N dias úteis contados a partir do dia SEGUINTE ao início, no fuso America/Sao_Paulo; não são
-- úteis sábados, domingos e os dias do calendário network_business_holiday. Devolve o início do dia seguinte ao último
-- dia útil (00h00 local). Só meta administrativa: nada muda de estado quando ela passa.
create function public.network_business_due(p_from timestamptz, p_days integer)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_day  date := (p_from at time zone 'America/Sao_Paulo')::date;
  v_left integer := greatest(coalesce(p_days, 0), 0);
begin
  while v_left > 0 loop
    v_day := v_day + 1;
    if extract(isodow from v_day) < 6
       and not exists (select 1 from public.network_business_holiday h where h.day = v_day) then
      v_left := v_left - 1;
    end if;
  end loop;
  return ((v_day + 1)::timestamp) at time zone 'America/Sao_Paulo';
end
$fn$;

-- A3: normalização usada na comparação de textos protegidos: minúsculas, acentos e cedilha do português removidos
-- (tabela fixa, sem extensão), espaços em branco (inclusive quebras de linha) colapsados em um, bordas aparadas.
create function public.network_text_norm(p text)
returns text
language sql
immutable
set search_path = ''
as $fn$
  select btrim(regexp_replace(translate(lower(coalesce(p, '')), 'áàâãäéèêëíìîïóòôõöúùûüçñ', 'aaaaaeeeeiiiiooooouuuucn'),
                              '\s+', ' ', 'g'))
$fn$;

-- A3 (AUDIT-CORRECTION-02): o texto COMUNICADO à pessoa afetada não pode levar identificadores (ids, e-mails,
-- sequências longas de dígitos), apelidos dos denunciantes do caso nem REPRODUÇÃO de conteúdo protegido do caso
-- (mensagens da evidência e relatos das denúncias). Reprodução = qualquer sequência contígua de 12 caracteres, após a
-- normalização (network_text_norm), presente tanto no texto comunicado quanto em um conteúdo protegido — integral ou
-- parcial, no início, meio ou fim. Linguagem padronizada: uma sequência que, sem os espaços das pontas, esteja INTEIRA
-- dentro do vocabulário público fixo (títulos e resumos das regras ativas do catálogo e os rótulos das seis
-- categorias) não conta; qualquer
-- sequência que avance além desse vocabulário (por exemplo, um nome logo depois do título da regra) continua recusada.
-- Custo: n-gramas de 12 do texto comunicado (≤ 989) unidos aos do conteúdo protegido por igualdade (hash), uma vez por
-- envio; acima de 2.000.000 de caracteres protegidos no caso, recusa sem verificar ('VERIFICATION_LIMIT', falha fechada).
-- Devolve null quando aceitável, ou só o motivo (nunca o trecho).
create function public.network_public_text_issue(p_case uuid, p_text text)
returns text
language plpgsql
stable
set search_path = ''
as $fn$
#variable_conflict error
declare
  c_gram  constant integer := 12;
  c_limit constant bigint  := 2000000;
  v_text  text;
  v_total bigint;
begin
  if p_text is null or char_length(btrim(p_text)) not between 30 and 1000 then
    return 'LENGTH';
  end if;
  if p_text ~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
     or p_text ~* '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}'
     or p_text ~ '[0-9][0-9 .()/-]{7,}[0-9]' then
    return 'IDENTIFIER';
  end if;
  v_text := public.network_text_norm(p_text);
  if exists (select 1 from public.network_report r join public.network_participation p on p.user_id = r.reporter_id
              where r.case_id = p_case and char_length(public.network_text_norm(p.nickname)) >= 3
                and position(public.network_text_norm(p.nickname) in v_text) > 0) then
    return 'REPORTER_IDENTITY';
  end if;
  select coalesce(sum(char_length(x.body)), 0) into v_total
    from (select e.body from public.network_report r join public.network_report_evidence e on e.report_id = r.id
           where r.case_id = p_case
          union all
          select r.details from public.network_report r where r.case_id = p_case and r.details is not null) x;
  if v_total > c_limit then
    return 'VERIFICATION_LIMIT';
  end if;
  if exists (
    with prot as (
      select public.network_text_norm(e.body) as t
        from public.network_report r join public.network_report_evidence e on e.report_id = r.id
       where r.case_id = p_case
      union
      select public.network_text_norm(r.details) from public.network_report r
       where r.case_id = p_case and r.details is not null
    ),
    pg as (
      select distinct substr(pr.t, k, c_gram) as g
        from prot pr, generate_series(1, char_length(pr.t) - c_gram + 1) k
    ),
    tg as (
      select distinct substr(v_text, k, c_gram) as g from generate_series(1, char_length(v_text) - c_gram + 1) k
    ),
    std as (
      select public.network_text_norm(ru.title) as s from public.network_rule ru where ru.active
      union all
      select public.network_text_norm(ru.summary) from public.network_rule ru where ru.active
      union all
      select public.network_text_norm(l.label)
        from unnest(array['Assédio, ameaças ou intimidação', 'Fraude, golpe ou tentativa de fraude',
                          'Conteúdo ofensivo ou discriminatório', 'Spam ou contato comercial indesejado',
                          'Compartilhamento indevido de dados pessoais',
                          'Outros comportamentos contrários às regras da comunidade']) l(label)
    )
    select 1 from pg join tg on tg.g = pg.g
     where not exists (select 1 from std where position(btrim(pg.g) in std.s) > 0)
  ) then
    return 'PROTECTED_CONTENT';
  end if;
  return null;
end
$fn$;

-- A2: encerramento ADMINISTRATIVO. Mesmos efeitos homologados da transição para LEFT de network_apply (5409/5414):
-- estado LEFT, left_at, fim da pausa e revogação das autorizações — registrada como 'MODERATION', nunca como saída
-- voluntária. Conexões, solicitações e conversas seguem a semântica homologada da saída (left_at). Quem já saiu ou nunca
-- participou não muda (devolve null). Devolve o left_at gravado.
create function public.network_terminate_participation(p_uid uuid)
returns timestamptz
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_current text;
  v_at      timestamptz;
begin
  select p.status into v_current from public.network_participation p where p.user_id = p_uid for update;
  if not found or v_current = 'LEFT' then
    return null;
  end if;
  update public.network_participation p
     set status = 'LEFT', left_at = now(), paused_at = null, updated_at = now()
   where p.user_id = p_uid
  returning p.left_at into v_at;
  with gone as (
    delete from public.network_consent c where c.user_id = p_uid returning c.purpose, c.version
  )
  insert into public.network_consent_event (user_id, purpose, version, action, reason)
  select p_uid, g.purpose, g.version, 'REVOKED', 'MODERATION' from gone g;
  return v_at;
end
$fn$;

-- ---------------------------------------------------------------- substituições controladas (definição canônica + patches)

create or replace function public.network_status_for(p_uid uuid)
returns jsonb
language plpgsql
stable
set search_path = ''
as $fn$
declare
  r           public.network_participation%rowtype;
  v_email     boolean;
  v_postal    text;
  v_has_loc   boolean;
  v_published text[];
  v_granted   text[];
  v_missing   text[];
  v_restr     jsonb;
begin
  select u.email_confirmed_at is not null into v_email from auth.users u where u.id = p_uid;
  select l.postal_code_status into v_postal from public.collector_location l where l.user_id = p_uid;
  v_has_loc := found;
  select * into r from public.network_participation p where p.user_id = p_uid;
  v_published := array(select d.purpose from public.network_consent_document d where d.status = 'PUBLISHED' order by d.purpose);
  v_granted := array(select c.purpose
                       from public.network_consent c
                       join public.network_consent_document d
                         on d.purpose = c.purpose and d.version = c.version and d.status = 'PUBLISHED'
                      where c.user_id = p_uid
                      order by c.purpose);
  v_missing := public.network_missing_requirements(coalesce(v_email, false), v_has_loc, r.nickname, r.reach, v_published, v_granted);
  -- CI-03c-2b (5428): restrição individual VIGENTE da Rede (suspensão, cautelar ou encerramento). Só a Rede: a conta,
  -- o acervo e a Pokédex não passam por aqui. Enquanto vigente, ninguém ativa nem retoma (pendência NETWORK_RESTRICTED).
  v_restr := public.network_restriction_info(p_uid);
  if v_restr is not null then
    v_missing := v_missing || 'NETWORK_RESTRICTED'::text;
  end if;
  return jsonb_build_object(
    'status',            case when v_restr is not null and r.status in ('ACTIVE', 'PAUSED') then 'RESTRICTED'
                              else public.network_derived_status(r.status, v_missing) end,
    'persisted_status',  r.status,
    'nickname',          r.nickname,
    'reach',             r.reach,
    'effective_reach',   case when r.reach is null then null
                              else public.network_effective_reach(r.reach, v_postal, 'SHOW_NEIGHBORHOOD' = any (v_granted)) end,
    'eligible',          cardinality(v_missing) = 0,
    'missing',           to_jsonb(v_missing),
    'documents',         coalesce((select jsonb_object_agg(d.purpose, d.version)
                                     from public.network_consent_document d where d.status = 'PUBLISHED'), '{}'::jsonb),
    'consents',          coalesce((select jsonb_object_agg(c.purpose, jsonb_build_object(
                                            'version', c.version,
                                            'granted_at', c.granted_at,
                                            'current', c.purpose = any (v_granted)))
                                     from public.network_consent c where c.user_id = p_uid), '{}'::jsonb),
    'email_confirmed',   coalesce(v_email, false),
    'has_location',      v_has_loc,
    'postal_code_status', v_postal,
    'nickname_change_available_at', case when r.status in ('ACTIVE', 'PAUSED') and r.nickname_changed_at is not null
                                         then r.nickname_changed_at + interval '30 days' end,
    'activated_at',      r.activated_at,
    'paused_at',         r.paused_at,
    'left_at',           r.left_at,
    'discovery_open',    public.network_discovery_open(),
    'restriction',       v_restr,
    -- A2: a última saída foi o encerramento compulsório (não a saída voluntária), mesmo depois de revertido.
    'left_by_moderation', coalesce(r.status = 'LEFT' and exists (select 1 from public.network_decision d
                                   where d.subject_id = p_uid and d.kind = 'TERMINATION'
                                     and d.participation_left_at = r.left_at), false)
  );
end
$fn$;

create or replace function public.network_eligible_participants()
returns table (
  user_id               uuid,
  nickname              text,
  reach_effective       text,
  municipality_code     integer,
  federative_unit_code  smallint,
  immediate_region_code integer,
  neighborhood_key      text,
  neighborhood_capable  boolean
)
language sql
stable
set search_path = ''
as $fn$
  with docs as (
    select d.purpose, d.version from public.network_consent_document d where d.status = 'PUBLISHED'
  ),
  req as (
    select count(*) filter (where docs.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3 as ok
      from docs
  )
  select p.user_id,
         p.nickname,
         public.network_effective_reach(
           p.reach, l.postal_code_status,
           exists (select 1 from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
                    where c.user_id = p.user_id and c.purpose = 'SHOW_NEIGHBORHOOD')),
         l.municipality_code,
         l.federative_unit_code,
         m.immediate_region_code,
         lower(l.neighborhood),
         l.postal_code_status = 'CONFIRMED'
           and exists (select 1 from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
                        where c.user_id = p.user_id and c.purpose = 'SHOW_NEIGHBORHOOD')
    from public.network_participation p
    join auth.users u on u.id = p.user_id and u.email_confirmed_at is not null
    join public.collector_location l on l.user_id = p.user_id
    join public.geo_br_municipality m on m.code = l.municipality_code
    join public.user_age_profile a on a.user_id = p.user_id
   where p.status = 'ACTIVE'
     and not public.network_restriction_active(p.user_id)
     and btrim(p.nickname) <> ''
     and p.reach is not null
     and (select req.ok from req)
     and public.platform_age_band(public.platform_age_years(a.birth_year, a.birth_month, current_date)) = 'ADULT'
     and (select count(*) from public.network_consent c join docs d on d.purpose = c.purpose and d.version = c.version
           where c.user_id = p.user_id and c.purpose in ('TERMS_OF_USE', 'PRIVACY_POLICY', 'AGE_DECLARATION')) = 3
$fn$;

create or replace function public.network_request_status(r public.network_connection_request, p_viewer uuid)
returns text
language sql
stable
set search_path = ''
as $fn$
  select case
    when p_viewer = r.requester_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id)
             or exists (select 1 from public.network_block b
                         where b.pair_low = least(r.requester_id, r.recipient_id)
                           and b.pair_high = greatest(r.requester_id, r.recipient_id)
                           and b.created_at >= r.created_at) then 'UNAVAILABLE'
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status = 'CANCELLED' or r.entry_id is null then 'CANCELLED'
        when r.status = 'UNAVAILABLE' or public.network_request_left(r.recipient_id, r.created_at) then 'UNAVAILABLE'
        when pg_catalog.clock_timestamp() < r.expires_at then 'AWAITING'
        else 'NO_RESPONSE'
      end
    when p_viewer = r.recipient_id then
      case
        when public.network_opportunity_blocked(r.requester_id, r.recipient_id)
             or public.network_opportunity_blocked(r.recipient_id, r.requester_id)
             or exists (select 1 from public.network_block b
                         where b.pair_low = least(r.requester_id, r.recipient_id)
                           and b.pair_high = greatest(r.requester_id, r.recipient_id)
                           and b.created_at >= r.created_at) then null
        when public.network_request_left(r.requester_id, r.created_at) then null
        when r.status = 'ACCEPTED' then 'ACCEPTED'
        when r.status in ('CANCELLED', 'UNAVAILABLE') or r.entry_id is null then null
        when r.status = 'REFUSED' then 'REFUSED'
        when pg_catalog.clock_timestamp() >= r.expires_at then 'EXPIRED'
        when exists (select 1 from public.network_participation p
                      where p.user_id = r.requester_id and p.status = 'PAUSED')
             or public.network_restriction_active(r.requester_id) then null
        else 'PENDING'
      end
  end
$fn$;

create or replace function public.network_report_purge()
returns jsonb
language plpgsql
volatile
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_now     timestamptz := pg_catalog.clock_timestamp();
  v_expired integer;
  v_cases   integer;
  v_access  integer;
  v_events  integer;
begin
  update public.network_case c
     set status = 'CLOSED', closed_at = v_now, close_reason = 'EXPIRED'
   where c.status <> 'CLOSED' and c.last_report_at < v_now - interval '365 days';
  get diagnostics v_expired = row_count;
  update public.network_report r
     set status = 'CONCLUDED', updated_at = v_now
   where r.status <> 'CONCLUDED'
     and r.case_id in (select c.id from public.network_case c where c.status = 'CLOSED');
  delete from public.network_case c where c.status = 'CLOSED' and c.closed_at < v_now - interval '180 days'
     and not public.network_case_preserved(c.id, v_now);  -- CI-03c-2b (5428, A4): prazo de recurso, recurso pendente ou preservação excepcional
  get diagnostics v_cases = row_count;
  delete from public.network_moderation_access a where a.created_at < v_now - interval '24 months';
  get diagnostics v_access = row_count;
  delete from public.network_moderator_event e where e.created_at < v_now - interval '24 months';
  get diagnostics v_events = row_count;
  return jsonb_build_object('cases_expired', v_expired, 'cases_deleted', v_cases, 'access_deleted', v_access,
                            'role_events_deleted', v_events);
end
$fn$;

create or replace function public.moderation_whoami()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  m     public.network_moderator%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  select * into m from public.network_moderator x where x.user_id = v_uid;
  return jsonb_build_object('is_moderator', found, 'can_identify_reporters', coalesce(m.can_identify_reporters, false),
                            'can_review_appeals', exists (select 1 from public.network_reviewer v where v.user_id = v_uid));
end
$fn$;

create or replace function public.moderation_list_cases(p_status text default 'ACTIVE', p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid  uuid := auth.uid();
  v_rows jsonb;
  v_n    integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_status is null or p_status not in ('ACTIVE', 'CLOSED') or p_limit is null or p_offset is null
     or p_limit not between 1 and 100 or p_offset not between 0 and 10000 then
    raise exception 'INVALID_PAGE' using errcode = '22023';
  end if;
  with page as (
    select c.* from public.network_case c
     where ((p_status = 'ACTIVE' and c.status <> 'CLOSED') or (p_status = 'CLOSED' and c.status = 'CLOSED'))
       and not public.network_moderation_conflict(v_uid, c.id)  -- CI-03c-2b (5428, DR8)
     order by case c.priority when 'CRITICAL' then 0 when 'HIGH' then 1 else 2 end, c.last_report_at, c.id
     limit p_limit + 1 offset p_offset
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'case_id', pg.id, 'status', pg.status, 'priority', pg.priority,
           'categories', (select jsonb_agg(distinct r.category) from public.network_report r where r.case_id = pg.id),
           'reports', (select count(*) from public.network_report r where r.case_id = pg.id),
           'independent_reporters', (select count(distinct coalesce(r.reporter_id::text, r.id::text)) from public.network_report r where r.case_id = pg.id),
           'created_at', pg.created_at, 'last_report_at', pg.last_report_at,
           'review_started_at', pg.review_started_at, 'closed_at', pg.closed_at)
           order by case pg.priority when 'CRITICAL' then 0 when 'HIGH' then 1 else 2 end, pg.last_report_at, pg.id), '[]'::jsonb),
         count(*)
    into v_rows, v_n from page pg;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
  end if;
  return jsonb_build_object('status', 'OK', 'cases', v_rows, 'has_more', v_n > p_limit);
end
$fn$;

create or replace function public.moderation_get_case(p_case uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  c     public.network_case%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  select * into c from public.network_case x where x.id = p_case;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, c.id, null, 'CASE_VIEW', p_justification);
  return jsonb_build_object(
    'status', 'OK',
    'case', jsonb_build_object('case_id', c.id, 'status', c.status, 'priority', c.priority, 'created_at', c.created_at,
                               'last_report_at', c.last_report_at, 'review_started_at', c.review_started_at,
                               'closed_at', c.closed_at, 'close_reason', c.close_reason,
                               'reported_account_active', c.reported_id is not null,
                               'reported_nickname', (select r.context_snapshot ->> 'nickname' from public.network_report r
                                                      where r.case_id = c.id order by r.created_at desc limit 1)),
    'reports', (select coalesce(jsonb_agg(jsonb_build_object(
                  'report_id', x.id, 'reporter_alias', 'Denunciante ' || x.alias, 'target', x.target_kind,
                  'context', x.context_kind, 'category', x.category, 'details', x.details, 'status', x.status,
                  'created_at', x.created_at, 'evidence_items', (select count(*) from public.network_report_evidence e where e.report_id = x.id))
                  order by x.created_at, x.id), '[]'::jsonb)
                  from (select y.*, dense_rank() over (order by y.first_at, y.rk) as alias
                          from (select r.*, coalesce(r.reporter_id::text, r.id::text) as rk,
                                       min(r.created_at) over (partition by coalesce(r.reporter_id::text, r.id::text)) as first_at
                                  from public.network_report r where r.case_id = c.id) y) x),
    'notes', (select coalesce(jsonb_agg(jsonb_build_object('created_at', n.created_at, 'note', n.note, 'mine', n.moderator_id = v_uid)
                                        order by n.created_at), '[]'::jsonb)
                from public.network_case_note n where n.case_id = c.id));
end
$fn$;

create or replace function public.moderation_start_review(p_case uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_case c set status = 'IN_REVIEW', review_started_at = coalesce(c.review_started_at, v_now)
   where c.id = p_case and c.status = 'OPEN';
  if not found then
    return jsonb_build_object('status', case when exists (select 1 from public.network_case c where c.id = p_case and c.status = 'IN_REVIEW')
                                             then 'IN_REVIEW' else 'NOT_FOUND' end);
  end if;
  update public.network_report r set status = 'IN_REVIEW', updated_at = v_now where r.case_id = p_case and r.status = 'RECEIVED';
  perform public.network_moderation_log(v_uid, p_case, null, 'REVIEW_START', p_justification);
  return jsonb_build_object('status', 'IN_REVIEW');
end
$fn$;

create or replace function public.moderation_set_priority(p_case uuid, p_priority text, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  if p_priority is null or p_priority not in ('CRITICAL', 'HIGH', 'NORMAL') then
    return jsonb_build_object('status', 'INVALID');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_case c set priority = p_priority, priority_manual = true where c.id = p_case and c.status <> 'CLOSED';
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, p_case, null, 'PRIORITY', p_justification);
  return jsonb_build_object('status', 'OK', 'priority', p_priority);
end
$fn$;

create or replace function public.moderation_get_evidence(p_case uuid, p_report uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if not exists (select 1 from public.network_report r join public.network_case c on c.id = r.case_id
                  where r.id = p_report and r.case_id = p_case
                    and (c.status = 'IN_REVIEW' or public.network_review_access(p_case, v_uid))) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, p_case, p_report, 'EVIDENCE', p_justification);
  return jsonb_build_object(
    'status', 'OK',
    'context', (select r.context_snapshot from public.network_report r where r.id = p_report),
    'messages', (select coalesce(jsonb_agg(jsonb_build_object('position', e.ordinal, 'author', e.author_role,
                                                              'body', e.body, 'sent_at', e.sent_at)
                                           order by e.ordinal desc), '[]'::jsonb)
                   from public.network_report_evidence e where e.report_id = p_report));
end
$fn$;

create or replace function public.moderation_reveal_reporter(p_case uuid, p_report uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_rep uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.network_moderator m where m.user_id = v_uid and m.can_identify_reporters) then
    return jsonb_build_object('status', 'NOT_AUTHORIZED');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  select r.reporter_id into v_rep from public.network_report r join public.network_case c on c.id = r.case_id
   where r.id = p_report and r.case_id = p_case and c.status = 'IN_REVIEW';
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_moderation_log(v_uid, p_case, p_report, 'REPORTER_IDENTITY', p_justification);
  return jsonb_build_object(
    'status', 'OK',
    'reporter_nickname', (select p.nickname from public.network_participation p where p.user_id = v_rep),
    'account_active', v_rep is not null,
    'reports_last_90_days', (select count(*) from public.network_report r2
                              where v_rep is not null and r2.reporter_id = v_rep and r2.created_at > pg_catalog.clock_timestamp() - interval '90 days'));
end
$fn$;

create or replace function public.moderation_add_note(p_case uuid, p_note text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_note is null or char_length(btrim(p_note)) not between 1 and 2000 then
    return jsonb_build_object('status', 'INVALID');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if not exists (select 1 from public.network_case c where c.id = p_case and c.status <> 'CLOSED') then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  insert into public.network_case_note (case_id, moderator_id, note) values (p_case, v_uid, btrim(p_note));
  perform public.network_moderation_log(v_uid, p_case, null, 'NOTE', 'Anotação administrativa registrada no caso');
  return jsonb_build_object('status', 'OK');
end
$fn$;

create or replace function public.moderation_close_case(p_case uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  -- CI-03c-2b (5428, DR8): moderador que é parte do caso (denunciado ou denunciante) não o vê nem age nele.
  if public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_case c set status = 'CLOSED', closed_at = v_now, close_reason = 'NO_ACTION'
   where c.id = p_case and c.status <> 'CLOSED';
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;
  -- CI-03c-2b (5428): encerrar sem ação levanta a cautelar vigente do caso, com aviso ao afetado.
  perform public.network_decision_lift_precautions(p_case, v_uid, p_justification);
  perform public.network_moderation_log(v_uid, p_case, null, 'CLOSE', p_justification);
  return jsonb_build_object('status', 'CLOSED');
end
$fn$;

-- ---------------------------------------------------------------- públicas do moderador
-- O que é possível decidir neste caso, sem identidades: revisor elegível existe? cautelar admissível? regras vigentes,
-- decisões já tomadas no caso e histórico agregado da pessoa afetada (24 meses; sem cautelares nem anuladas).
create function public.moderation_decision_options(p_case uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  c     public.network_case%rowtype;
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  select * into c from public.network_case x where x.id = p_case;
  if not found or public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  return jsonb_build_object(
    'status', 'OK',
    'case_status', c.status,
    'can_decide', c.status = 'IN_REVIEW' and c.reported_id is not null,
    'reviewer_available', exists (select 1 from public.network_reviewer v
                                   where public.network_reviewer_eligible(v.user_id, p_case, v_uid)),
    'categories', (select coalesce(jsonb_agg(distinct r.category), '[]'::jsonb) from public.network_report r where r.case_id = p_case),
    'evidence_consulted', exists (select 1 from public.network_moderation_access a
                                   where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid),
    'precaution_in_case', exists (select 1 from public.network_decision d where d.case_id = p_case and d.kind = 'PRECAUTION'),
    'precaution_recent', c.reported_id is not null
                         and exists (select 1 from public.network_decision d
                                      where d.subject_id = c.reported_id and d.kind = 'PRECAUTION'
                                        and d.starts_at > v_now - interval '30 days'),
    'subject_restricted', public.network_restriction_active(c.reported_id),
    'rules', (select coalesce(jsonb_agg(jsonb_build_object('code', r.code, 'version', r.version, 'terms_ref', r.terms_ref,
                                                           'title', r.title, 'summary', r.summary, 'categories', to_jsonb(r.categories))
                                        order by r.terms_ref, r.code), '[]'::jsonb)
                from public.network_rule r
               where r.active and r.version = (select max(r2.version) from public.network_rule r2 where r2.code = r.code and r2.active)),
    'decisions', (select coalesce(jsonb_agg(jsonb_build_object(
                    'decision_id', d.id, 'kind', d.kind, 'effective_kind', public.network_decision_kind(d.id),
                    'category', d.category, 'rule_code', d.rule_code, 'rule_version', d.rule_version,
                    'decided_at', d.decided_at, 'starts_at', d.starts_at,
                    'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),
                    'reclassified', d.reclassification is not null,
                    'annulled', exists (select 1 from public.network_decision_event e where e.decision_id = d.id and e.kind = 'ANNULLED'),
                    'in_effect', d.kind <> 'WARNING' and public.network_decision_end(d.id) > v_now,
                    'mine', d.decided_by = v_uid,
                    'appeal_status', (select a.status from public.network_appeal a where a.decision_id = d.id))
                    order by d.decided_at), '[]'::jsonb)
                    from public.network_decision d where d.case_id = p_case),
    'history', (select coalesce(jsonb_object_agg(h.k, h.n), '{}'::jsonb)
                  from (select public.network_decision_kind(d.id) as k, count(*) as n
                          from public.network_decision d
                         where c.reported_id is not null and d.subject_id = c.reported_id and d.case_id <> p_case
                           and d.kind <> 'PRECAUTION' and d.decided_at > v_now - interval '24 months'
                           and not exists (select 1 from public.network_decision_event e where e.decision_id = d.id and e.kind = 'ANNULLED')
                         group by 1) h));
end
$fn$;

-- Decisão fundamentada (DR1–DR5, A1; AUDIT-CORRECTION-01). Nada é automático: exige moderador fora das partes, caso em
-- apuração, categoria VINCULADA às denúncias do caso (ou reenquadramento fundamentado, com evidência consultada por quem
-- decide), regra do catálogo vigente que enquadre essa categoria, fundamentação interna e fundamentação comunicada
-- (validada no servidor). Medida restritiva só com revisor elegível. Idempotente pela chave da decisão.
create function public.moderation_decide(p_case uuid, p_kind text, p_category text, p_rule_code text, p_rationale text,
                                         p_public_rationale text, p_reclassification text, p_precaution_days integer,
                                         p_decision_key uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid   uuid := auth.uid();
  v_now   timestamptz;
  c       public.network_case%rowtype;
  v_ver   text;
  v_rcats text[];
  v_ccats text[];
  v_issue text;
  v_id    uuid;
  v_end   timestamptz;
  v_left  timestamptz;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_case is null or p_decision_key is null or public.network_moderation_conflict(v_uid, p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if p_kind is null or p_kind not in ('WARNING', 'PRECAUTION', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION')
     or p_category is null or p_category not in ('HARASSMENT', 'FRAUD', 'OFFENSIVE', 'SPAM', 'PERSONAL_DATA', 'OTHER')
     or (p_kind = 'PRECAUTION') <> (p_precaution_days is not null)
     or (p_precaution_days is not null and p_precaution_days not between 1 and 7)
     or (p_kind = 'PRECAUTION' and p_reclassification is not null) then
    return jsonb_build_object('status', 'INVALID');
  end if;
  if p_rationale is null or char_length(btrim(p_rationale)) not between 30 and 1000 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  select r.version, r.categories into v_ver, v_rcats from public.network_rule r
   where r.code = p_rule_code and r.active order by r.version desc limit 1;
  if v_ver is null then
    return jsonb_build_object('status', 'INVALID_RULE');
  end if;
  -- A1: a regra precisa enquadrar a categoria.
  if not (p_category = any (v_rcats)) then
    return jsonb_build_object('status', 'RULE_CATEGORY_MISMATCH');
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-case:' || p_case::text, 0));
  select d.id into v_id from public.network_decision d where d.case_id = p_case and d.decision_key = p_decision_key;
  if found then
    return jsonb_build_object('status', 'DECIDED', 'decision_id', v_id);
  end if;
  select * into c from public.network_case x where x.id = p_case for update;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if c.status <> 'IN_REVIEW' then
    return jsonb_build_object('status', 'NOT_IN_REVIEW');
  end if;
  if c.reported_id is null then
    return jsonb_build_object('status', 'SUBJECT_UNAVAILABLE');
  end if;
  -- A1: vínculo com os fatos do caso. Categoria relatada nas denúncias; fora delas, só reenquadramento fundamentado,
  -- com evidência do caso consultada (acesso registrado) por quem decide. Reenquadrar sem necessidade é recusado.
  v_ccats := array(select distinct r.category from public.network_report r where r.case_id = p_case order by 1);
  if p_category = any (v_ccats) then
    if p_reclassification is not null then
      return jsonb_build_object('status', 'INVALID');
    end if;
  else
    if p_reclassification is null or char_length(btrim(p_reclassification)) not between 30 and 1000 then
      return jsonb_build_object('status', 'CATEGORY_NOT_IN_CASE');
    end if;
    if not exists (select 1 from public.network_moderation_access a
                    where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid) then
      return jsonb_build_object('status', 'EVIDENCE_NOT_CONSULTED');
    end if;
  end if;
  -- A3: a fundamentação comunicada é validada no servidor (sem identidades, identificadores ou conteúdo protegido).
  v_issue := public.network_public_text_issue(p_case, p_public_rationale);
  if v_issue is not null then
    return jsonb_build_object('status', 'PUBLIC_TEXT_REJECTED', 'reason', v_issue);
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-subject:' || c.reported_id::text, 0));
  -- DR3 e A1: suspensão, cautelar e encerramento só com revisor independente elegível neste caso.
  if p_kind <> 'WARNING'
     and not exists (select 1 from public.network_reviewer v where public.network_reviewer_eligible(v.user_id, p_case, v_uid)) then
    return jsonb_build_object('status', 'NO_REVIEWER');
  end if;
  if p_kind = 'PRECAUTION' then
    -- DR5: só situação grave relatada no caso, com evidência consultada (acesso auditado) por quem decide.
    if p_category not in ('HARASSMENT', 'FRAUD', 'PERSONAL_DATA')
       or not exists (select 1 from public.network_report r where r.case_id = p_case and r.category = p_category) then
      return jsonb_build_object('status', 'NOT_GRAVE');
    end if;
    if not exists (select 1 from public.network_moderation_access a
                    where a.case_id = p_case and a.kind = 'EVIDENCE' and a.moderator_id = v_uid) then
      return jsonb_build_object('status', 'EVIDENCE_NOT_CONSULTED');
    end if;
    -- Sem cadeia: uma por caso e nenhuma nova para a mesma pessoa em 30 dias do início da anterior.
    if exists (select 1 from public.network_decision d where d.case_id = p_case and d.kind = 'PRECAUTION') then
      return jsonb_build_object('status', 'PRECAUTION_EXISTS');
    end if;
    if exists (select 1 from public.network_decision d
                where d.subject_id = c.reported_id and d.kind = 'PRECAUTION'
                  and d.starts_at > pg_catalog.clock_timestamp() - interval '30 days') then
      return jsonb_build_object('status', 'PRECAUTION_RECENT');
    end if;
  end if;

  if p_kind = 'TERMINATION' then
    -- DR2 e A2: encerramento ADMINISTRATIVO (efeitos da saída LEFT, revogação 'MODERATION'), sem ação do sancionado.
    v_left := public.network_terminate_participation(c.reported_id);
  end if;
  v_now := pg_catalog.clock_timestamp();
  v_end := case p_kind when 'WARNING' then v_now
                       when 'SUSPENSION_7' then v_now + interval '7 days'
                       when 'SUSPENSION_30' then v_now + interval '30 days'
                       when 'PRECAUTION' then v_now + make_interval(days => p_precaution_days)
                       else null end;
  insert into public.network_decision (subject_id, case_id, decision_key, kind, category, rule_code, rule_version,
                                       rationale, public_rationale, case_categories, reclassification, participation_left_at,
                                       decided_by, decided_at, starts_at, ends_at)
  values (c.reported_id, p_case, p_decision_key, p_kind, p_category, p_rule_code, v_ver, btrim(p_rationale),
          btrim(p_public_rationale), v_ccats, nullif(btrim(coalesce(p_reclassification, '')), ''), v_left, v_uid,
          v_now, v_now, v_end)
  returning id into v_id;
  if p_kind <> 'PRECAUTION' then
    -- Decisão definitiva: substitui a cautelar vigente do caso e encerra o caso com ação.
    insert into public.network_decision_event (decision_id, kind, effect_ends_at, actor_id, rationale)
    select d.id, 'SUPERSEDED', v_now, v_uid, 'Substituída pela decisão definitiva do caso'
      from public.network_decision d
     where d.case_id = p_case and d.kind = 'PRECAUTION' and d.id <> v_id and public.network_decision_end(d.id) > v_now;
    update public.network_case x set status = 'CLOSED', closed_at = v_now, close_reason = 'ACTION' where x.id = p_case;
    update public.network_report r set status = 'CONCLUDED', updated_at = v_now where r.case_id = p_case;
  end if;
  perform public.network_sanction_notify(c.reported_id, v_id, 'DECISION');
  perform public.network_sanction_log(v_uid, c.reported_id, p_case, v_id, 'DECISION',
                                      case when p_reclassification is null then p_rationale
                                           else left(btrim(p_rationale) || ' | Reenquadramento: ' || btrim(p_reclassification), 1000) end);
  return jsonb_build_object('status', 'DECIDED', 'decision_id', v_id);
end
$fn$;

-- Fila de revisão (só revisores; sem itens em que a pessoa é decisora ou parte): recursos pendentes, cautelares
-- vigentes sem reavaliação e pedidos de retorno. Sem identidades; com o histórico agregado da pessoa afetada e as duas
-- fundamentações (interna e comunicada: acesso administrativo autorizado). Metas em dias úteis (A4): recurso 5,
-- cautelar 2, retorno 20 — administrativas, sem efeito automático.
create function public.moderation_list_reviews()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.network_reviewer v where v.user_id = v_uid) then
    return jsonb_build_object('status', 'NOT_REVIEWER');
  end if;
  return jsonb_build_object('status', 'OK', 'items', (
    select coalesce(jsonb_agg(x.item order by x.due_by, x.item ->> 'decision_id'), '[]'::jsonb) from (
      select v_now as due_by, null::jsonb as item where false
      union all
      select public.network_business_due(a.filed_at, 5), jsonb_build_object(
               'type', 'APPEAL', 'appeal_id', a.id, 'decision_id', d.id, 'case_id', d.case_id,
               'kind', public.network_decision_kind(d.id), 'category', d.category,
               'rule', (select jsonb_build_object('code', r.code, 'version', r.version, 'title', r.title, 'terms_ref', r.terms_ref)
                          from public.network_rule r where r.code = d.rule_code and r.version = d.rule_version),
               'rationale', d.rationale, 'public_rationale', d.public_rationale, 'reclassification', d.reclassification,
               'decided_at', d.decided_at, 'starts_at', d.starts_at,
               'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),
               'statement', a.statement, 'filed_at', a.filed_at, 'due_by', public.network_business_due(a.filed_at, 5))
        from public.network_appeal a join public.network_decision d on d.id = a.decision_id
       where a.status = 'PENDING' and public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by)
      union all
      select public.network_business_due(d.decided_at, 2), jsonb_build_object(
               'type', 'PRECAUTION', 'decision_id', d.id, 'case_id', d.case_id, 'kind', d.kind, 'category', d.category,
               'rule', (select jsonb_build_object('code', r.code, 'version', r.version, 'title', r.title, 'terms_ref', r.terms_ref)
                          from public.network_rule r where r.code = d.rule_code and r.version = d.rule_version),
               'rationale', d.rationale, 'public_rationale', d.public_rationale, 'decided_at', d.decided_at, 'starts_at', d.starts_at,
               'ends_at', public.network_decision_end(d.id), 'due_by', public.network_business_due(d.decided_at, 2))
        from public.network_decision d
       where d.kind = 'PRECAUTION' and public.network_decision_end(d.id) > v_now
         and not exists (select 1 from public.network_decision_event e
                          where e.decision_id = d.id and e.kind in ('PRECAUTION_MAINTAINED', 'LIFTED', 'SUPERSEDED', 'ANNULLED'))
         and public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by)
      union all
      select public.network_business_due(q.filed_at, 20), jsonb_build_object(
               'type', 'RETURN', 'request_id', q.id, 'decision_id', d.id, 'kind', d.kind, 'category', d.category,
               'rule', (select jsonb_build_object('code', r.code, 'version', r.version, 'title', r.title, 'terms_ref', r.terms_ref)
                          from public.network_rule r where r.code = d.rule_code and r.version = d.rule_version),
               'rationale', d.rationale, 'public_rationale', d.public_rationale, 'decided_at', d.decided_at,
               'statement', q.statement, 'filed_at', q.filed_at,
               'history', (select coalesce(jsonb_object_agg(h.k, h.n), '{}'::jsonb)
                             from (select public.network_decision_kind(d2.id) as k, count(*) as n
                                     from public.network_decision d2
                                    where d.subject_id is not null and d2.subject_id = d.subject_id and d2.id <> d.id
                                      and d2.kind <> 'PRECAUTION' and d2.decided_at > v_now - interval '24 months'
                                      and not exists (select 1 from public.network_decision_event e
                                                       where e.decision_id = d2.id and e.kind = 'ANNULLED')
                                    group by 1) h),
               'due_by', public.network_business_due(q.filed_at, 20))
        from public.network_return_request q join public.network_decision d on d.id = q.decision_id
       where q.status = 'PENDING' and public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by)
    ) x));
end
$fn$;

-- Reavaliação prioritária da cautelar (DR5): manter até o fim registrado (máximo 7 dias) ou levantar já.
create function public.moderation_review_precaution(p_decision uuid, p_outcome text, p_rationale text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz;
  d     public.network_decision%rowtype;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.network_reviewer v where v.user_id = v_uid) then
    return jsonb_build_object('status', 'NOT_REVIEWER');
  end if;
  select * into d from public.network_decision x where x.id = p_decision and x.kind = 'PRECAUTION';
  if not found or public.network_moderation_conflict(v_uid, d.case_id) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if not public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by) then
    return jsonb_build_object('status', 'SAME_PERSON');
  end if;
  if p_outcome is null or p_outcome not in ('MAINTAIN', 'LIFT') then
    return jsonb_build_object('status', 'INVALID');
  end if;
  if p_rationale is null or char_length(btrim(p_rationale)) not between 30 and 1000 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));
  v_now := pg_catalog.clock_timestamp();
  if public.network_decision_end(d.id) <= v_now then
    return jsonb_build_object('status', 'NOT_IN_EFFECT');
  end if;
  if exists (select 1 from public.network_decision_event e
              where e.decision_id = d.id and e.kind in ('PRECAUTION_MAINTAINED', 'LIFTED', 'SUPERSEDED', 'ANNULLED')) then
    return jsonb_build_object('status', 'ALREADY_REVIEWED');
  end if;
  insert into public.network_decision_event (decision_id, kind, effect_ends_at, actor_id, rationale)
  values (d.id, case p_outcome when 'LIFT' then 'LIFTED' else 'PRECAUTION_MAINTAINED' end,
          case p_outcome when 'LIFT' then v_now else d.ends_at end, v_uid, btrim(p_rationale));
  if p_outcome = 'LIFT' then
    perform public.network_sanction_notify(d.subject_id, d.id, 'PRECAUTION_LIFTED');
  end if;
  perform public.network_sanction_log(v_uid, d.subject_id, d.case_id, d.id, 'PRECAUTION_REVIEW', p_rationale);
  return jsonb_build_object('status', case p_outcome when 'LIFT' then 'LIFTED' else 'MAINTAINED' end);
end
$fn$;

-- Revisão do recurso (DR4): manter, reduzir ou anular. Redução nunca prolonga (fim = menor entre o fim efetivo e o início
-- + a nova duração) e não se aplica à cautelar; anulação cessa o efeito JÁ e tira a decisão do histórico. Nada é
-- restaurado (A3): conexões, solicitações e conversas encerradas continuam encerradas; outras decisões seguem valendo.
create function public.moderation_review_appeal(p_appeal uuid, p_outcome text, p_reduce_to text, p_rationale text,
                                                p_public_rationale text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid  uuid := auth.uid();
  v_now  timestamptz;
  a      public.network_appeal%rowtype;
  d      public.network_decision%rowtype;
  v_kind text;
  v_end  timestamptz;
  v_issue text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.network_reviewer v where v.user_id = v_uid) then
    return jsonb_build_object('status', 'NOT_REVIEWER');
  end if;
  select * into a from public.network_appeal x where x.id = p_appeal;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  select * into d from public.network_decision x where x.id = a.decision_id;
  if public.network_moderation_conflict(v_uid, d.case_id) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if not public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by) then
    return jsonb_build_object('status', 'SAME_PERSON');
  end if;
  v_kind := public.network_decision_kind(d.id);
  if p_outcome is null or p_outcome not in ('UPHOLD', 'REDUCE', 'ANNUL')
     or (p_outcome = 'REDUCE') <> (p_reduce_to is not null)
     or (p_outcome = 'REDUCE' and (v_kind = 'PRECAUTION' or p_reduce_to not in ('WARNING', 'SUSPENSION_7', 'SUSPENSION_30')
                                   or array_position(array['WARNING', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION'], p_reduce_to)
                                      >= array_position(array['WARNING', 'SUSPENSION_7', 'SUSPENSION_30', 'TERMINATION'], v_kind))) then
    return jsonb_build_object('status', 'INVALID');
  end if;
  if p_rationale is null or char_length(btrim(p_rationale)) not between 30 and 1000 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  v_issue := public.network_public_text_issue(d.case_id, p_public_rationale);
  if v_issue is not null then
    return jsonb_build_object('status', 'PUBLIC_TEXT_REJECTED', 'reason', v_issue);
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));
  select * into a from public.network_appeal x where x.id = p_appeal for update;
  if a.status <> 'PENDING' then
    return jsonb_build_object('status', 'ALREADY_REVIEWED');
  end if;
  v_now := pg_catalog.clock_timestamp();
  if p_outcome = 'ANNUL' then
    insert into public.network_decision_event (decision_id, kind, effect_ends_at, actor_id, rationale)
    values (d.id, 'ANNULLED', v_now, v_uid, btrim(p_rationale));
  elsif p_outcome = 'REDUCE' then
    v_end := least(public.network_decision_end(d.id),
                   d.starts_at + case p_reduce_to when 'SUSPENSION_7' then interval '7 days'
                                                  when 'SUSPENSION_30' then interval '30 days'
                                                  else interval '0' end);
    insert into public.network_decision_event (decision_id, kind, reduced_to, effect_ends_at, actor_id, rationale)
    values (d.id, 'REDUCED', p_reduce_to, v_end, v_uid, btrim(p_rationale));
  end if;
  update public.network_appeal x
     set status = case p_outcome when 'UPHOLD' then 'UPHELD' when 'REDUCE' then 'REDUCED' else 'ANNULLED' end,
         reduced_to = case when p_outcome = 'REDUCE' then p_reduce_to end,
         reviewer_id = v_uid, review_rationale = btrim(p_rationale), public_rationale = btrim(p_public_rationale),
         reviewed_at = v_now
   where x.id = a.id;
  perform public.network_sanction_notify(d.subject_id, d.id, 'APPEAL_RESULT');
  perform public.network_sanction_log(v_uid, d.subject_id, d.case_id, d.id, 'APPEAL_REVIEW', p_rationale);
  return jsonb_build_object('status', case p_outcome when 'UPHOLD' then 'UPHELD' when 'REDUCE' then 'REDUCED' else 'ANNULLED' end);
end
$fn$;

-- Pedido de retorno depois de encerramento (DR2): análise individual por revisor elegível. Conceder encerra a
-- restrição; a pessoa volta como participante NOVO (perfil e documentos de novo), sem restauração de nada.
create function public.moderation_review_return(p_request uuid, p_outcome text, p_rationale text, p_public_rationale text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz;
  q     public.network_return_request%rowtype;
  d     public.network_decision%rowtype;
  v_issue text;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.network_reviewer v where v.user_id = v_uid) then
    return jsonb_build_object('status', 'NOT_REVIEWER');
  end if;
  select * into q from public.network_return_request x where x.id = p_request;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  select * into d from public.network_decision x where x.id = q.decision_id;
  if public.network_moderation_conflict(v_uid, d.case_id) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if not public.network_reviewer_eligible(v_uid, d.case_id, d.decided_by) then
    return jsonb_build_object('status', 'SAME_PERSON');
  end if;
  if p_outcome is null or p_outcome not in ('GRANT', 'DENY') then
    return jsonb_build_object('status', 'INVALID');
  end if;
  if p_rationale is null or char_length(btrim(p_rationale)) not between 30 and 1000 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  v_issue := public.network_public_text_issue(d.case_id, p_public_rationale);
  if v_issue is not null then
    return jsonb_build_object('status', 'PUBLIC_TEXT_REJECTED', 'reason', v_issue);
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));
  select * into q from public.network_return_request x where x.id = p_request for update;
  if q.status <> 'PENDING' then
    return jsonb_build_object('status', 'ALREADY_REVIEWED');
  end if;
  v_now := pg_catalog.clock_timestamp();
  if p_outcome = 'GRANT' and public.network_decision_end(d.id) > v_now then
    insert into public.network_decision_event (decision_id, kind, effect_ends_at, actor_id, rationale)
    values (d.id, 'RETURN_GRANTED', v_now, v_uid, btrim(p_rationale));
  end if;
  update public.network_return_request x
     set status = case p_outcome when 'GRANT' then 'GRANTED' else 'DENIED' end,
         reviewer_id = v_uid, review_rationale = btrim(p_rationale), public_rationale = btrim(p_public_rationale),
         reviewed_at = v_now
   where x.id = q.id;
  perform public.network_sanction_notify(d.subject_id, d.id, 'RETURN_RESULT');
  perform public.network_sanction_log(v_uid, d.subject_id, d.case_id, d.id, 'RETURN_REVIEW', p_rationale);
  return jsonb_build_object('status', case p_outcome when 'GRANT' then 'GRANTED' else 'DENIED' end);
end
$fn$;

-- Preservação excepcional de evidências (A4): finalidade, justificativa, responsável e prazo de reavaliação (até 90
-- dias); no máximo duas por caso e uma vigente por vez. Nunca indefinida.
create function public.moderation_hold_evidence(p_case uuid, p_purpose text, p_justification text, p_days integer)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz;
  v_id  uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_case is null or public.network_moderation_conflict(v_uid, p_case)
     or not exists (select 1 from public.network_case c where c.id = p_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if p_purpose is null or p_purpose not in ('APPEAL_REVIEW', 'LEGAL_OBLIGATION', 'SAFETY_INVESTIGATION')
     or p_days is null or p_days not between 1 and 90 then
    return jsonb_build_object('status', 'INVALID');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 30 and 1000 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-case:' || p_case::text, 0));
  v_now := pg_catalog.clock_timestamp();
  if exists (select 1 from public.network_evidence_hold h where h.case_id = p_case and h.released_at is null and h.review_at > v_now) then
    return jsonb_build_object('status', 'HOLD_ACTIVE');
  end if;
  if (select count(*) from public.network_evidence_hold h where h.case_id = p_case) >= 2 then
    return jsonb_build_object('status', 'HOLD_LIMIT');
  end if;
  insert into public.network_evidence_hold (case_id, purpose, justification, created_by, created_at, review_at)
  values (p_case, p_purpose, btrim(p_justification), v_uid, v_now, v_now + make_interval(days => p_days))
  returning id into v_id;
  perform public.network_sanction_log(v_uid, null, p_case, null, 'EVIDENCE_HOLD', p_justification);
  return jsonb_build_object('status', 'HELD', 'hold_id', v_id, 'review_at', v_now + make_interval(days => p_days));
end
$fn$;

create function public.moderation_release_evidence_hold(p_hold uuid, p_justification text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid  uuid := auth.uid();
  v_case uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  if p_justification is null or char_length(btrim(p_justification)) not between 10 and 1000 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  select h.case_id into v_case from public.network_evidence_hold h where h.id = p_hold and h.released_at is null;
  if not found or public.network_moderation_conflict(v_uid, v_case) then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  update public.network_evidence_hold h set released_at = pg_catalog.clock_timestamp(), released_by = v_uid where h.id = p_hold;
  perform public.network_sanction_log(v_uid, null, v_case, null, 'EVIDENCE_HOLD_RELEASE', p_justification);
  return jsonb_build_object('status', 'RELEASED');
end
$fn$;

-- Indicadores agregados (sem identidades nem conteúdo).
create function public.moderation_sanction_indicators()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not public.network_is_moderator(v_uid) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  return jsonb_build_object(
    'status', 'OK',
    'decisions_90d', (select coalesce(jsonb_object_agg(x.kind, x.n), '{}'::jsonb)
                        from (select d.kind, count(*) as n from public.network_decision d
                               where d.decided_at > v_now - interval '90 days' group by d.kind) x),
    'restrictions_in_effect', (select count(*) from public.network_decision d
                                where d.kind <> 'WARNING' and public.network_decision_end(d.id) > v_now),
    'appeals_pending', (select count(*) from public.network_appeal a where a.status = 'PENDING'),
    'appeals_overdue', (select count(*) from public.network_appeal a
                         where a.status = 'PENDING' and public.network_business_due(a.filed_at, 5) < v_now),
    'precautions_overdue', (select count(*) from public.network_decision d
                             where d.kind = 'PRECAUTION' and public.network_decision_end(d.id) > v_now
                               and public.network_business_due(d.decided_at, 2) < v_now
                               and not exists (select 1 from public.network_decision_event e
                                                where e.decision_id = d.id
                                                  and e.kind in ('PRECAUTION_MAINTAINED', 'LIFTED', 'SUPERSEDED', 'ANNULLED'))),
    'holiday_calendar_until', (select max(h.day) from public.network_business_holiday h),
    'appeals_reviewed_90d', (select count(*) from public.network_appeal a where a.reviewed_at > v_now - interval '90 days'),
    'appeals_changed_90d', (select count(*) from public.network_appeal a
                             where a.reviewed_at > v_now - interval '90 days' and a.status in ('REDUCED', 'ANNULLED')),
    'avg_hours_appeal_review_90d', (select round((avg(extract(epoch from a.reviewed_at - a.filed_at)) / 3600)::numeric, 1)
                                      from public.network_appeal a where a.reviewed_at > v_now - interval '90 days'),
    'precautions_pending_review', (select count(*) from public.network_decision d
                                    where d.kind = 'PRECAUTION' and public.network_decision_end(d.id) > v_now
                                      and not exists (select 1 from public.network_decision_event e
                                                       where e.decision_id = d.id
                                                         and e.kind in ('PRECAUTION_MAINTAINED', 'LIFTED', 'SUPERSEDED', 'ANNULLED'))),
    'returns_pending', (select count(*) from public.network_return_request q where q.status = 'PENDING'),
    'evidence_holds_active', (select count(*) from public.network_evidence_hold h where h.released_at is null and h.review_at > v_now),
    'reviewers', (select count(*) from public.network_reviewer));
end
$fn$;

-- ---------------------------------------------------------------- públicas de administração (DR3)
-- Só ADMINISTRADOR concede ou revoga a revisão, nunca a si mesmo, e só a quem já é moderador; registrado.
create function public.admin_grant_appeal_reviewer(p_user uuid, p_reason text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.admin_user a where a.id = v_uid) then
    return jsonb_build_object('status', 'NOT_ADMIN');
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  if p_user = v_uid then
    return jsonb_build_object('status', 'SELF_GRANT_FORBIDDEN');
  end if;
  if p_user is null or not exists (select 1 from public.network_moderator m where m.user_id = p_user) then
    return jsonb_build_object('status', 'NOT_MODERATOR');
  end if;
  insert into public.network_reviewer (user_id, granted_by) values (p_user, v_uid)
  on conflict on constraint pk_network_reviewer do nothing;
  perform public.network_sanction_log(v_uid, p_user, null, null, 'REVIEWER_GRANT', p_reason);
  return jsonb_build_object('status', 'GRANTED');
end
$fn$;

create function public.admin_revoke_appeal_reviewer(p_user uuid, p_reason text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  if not exists (select 1 from public.admin_user a where a.id = v_uid) then
    return jsonb_build_object('status', 'NOT_ADMIN');
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 10 and 500 then
    return jsonb_build_object('status', 'JUSTIFICATION_REQUIRED');
  end if;
  delete from public.network_reviewer v where v.user_id = p_user;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  perform public.network_sanction_log(v_uid, p_user, null, null, 'REVIEWER_REVOKE', p_reason);
  return jsonb_build_object('status', 'REVOKED');
end
$fn$;

-- ---------------------------------------------------------------- públicas do colecionador (A2: qualquer estado na Rede)
-- Decisões sobre a própria conta, avisos e recursos. Sem identidade de denunciante ou moderador, sem caso, sem evidências
-- e SEM a fundamentação interna: só os textos comunicados, validados no servidor (A3).
create function public.list_my_moderation_decisions()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz := pg_catalog.clock_timestamp();
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  return jsonb_build_object(
    'status', 'OK',
    'unread', (select count(*) from public.network_moderation_notice n where n.recipient_id = v_uid and n.read_at is null),
    'notices', (select coalesce(jsonb_agg(jsonb_build_object('notice_id', x.id, 'kind', x.kind, 'decision_id', x.decision_id,
                                                             'created_at', x.created_at, 'read', x.read_at is not null)
                                          order by x.created_at desc, x.id), '[]'::jsonb)
                  from (select n.* from public.network_moderation_notice n where n.recipient_id = v_uid
                         order by n.created_at desc, n.id limit 50) x),
    'decisions', (select coalesce(jsonb_agg(jsonb_build_object(
                    'decision_id', d.id, 'kind', d.kind, 'effective_kind', public.network_decision_kind(d.id),
                    'category', d.category,
                    'rule', (select jsonb_build_object('code', r.code, 'version', r.version, 'title', r.title,
                                                       'terms_ref', r.terms_ref, 'summary', r.summary)
                               from public.network_rule r where r.code = d.rule_code and r.version = d.rule_version),
                    'public_rationale', d.public_rationale, 'decided_at', d.decided_at, 'starts_at', d.starts_at,
                    'ends_at', nullif(public.network_decision_end(d.id), 'infinity'::timestamptz),
                    'state', case when exists (select 1 from public.network_decision_event e where e.decision_id = d.id and e.kind = 'ANNULLED') then 'ANNULLED'
                                  when public.network_decision_kind(d.id) = 'WARNING' then 'RECORDED'
                                  when public.network_decision_end(d.id) > v_now then 'IN_EFFECT'
                                  else 'ENDED' end,
                    'appeal_deadline', d.decided_at + interval '15 days',
                    'can_appeal', v_now <= d.decided_at + interval '15 days'
                                  and not exists (select 1 from public.network_appeal a where a.decision_id = d.id),
                    'appeal', (select jsonb_build_object('status', a.status, 'filed_at', a.filed_at, 'reviewed_at', a.reviewed_at,
                                                         'reduced_to', a.reduced_to, 'public_rationale', a.public_rationale)
                                 from public.network_appeal a where a.decision_id = d.id),
                    'return_available_from', case when d.kind = 'TERMINATION' and public.network_decision_end(d.id) = 'infinity'::timestamptz
                                                  then greatest(d.decided_at + interval '12 months',
                                                                coalesce((select max(q.reviewed_at) from public.network_return_request q
                                                                           where q.decision_id = d.id) + interval '12 months',
                                                                         d.decided_at + interval '12 months')) end,
                    'return', (select jsonb_build_object('status', q.status, 'filed_at', q.filed_at, 'reviewed_at', q.reviewed_at,
                                                         'public_rationale', q.public_rationale)
                                 from public.network_return_request q where q.decision_id = d.id
                                 order by q.filed_at desc limit 1))
                    order by d.decided_at desc, d.id), '[]'::jsonb)
                    from public.network_decision d where d.subject_id = v_uid));
end
$fn$;

-- Recurso (DR4, A2): um por decisão, até 15 dias, pela própria pessoa afetada, em qualquer estado de participação.
-- Não suspende a medida.
create function public.file_my_appeal(p_decision uuid, p_statement text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  d     public.network_decision%rowtype;
  v_id  uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  select * into d from public.network_decision x where x.id = p_decision and x.subject_id = v_uid;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if p_statement is null or char_length(btrim(p_statement)) not between 20 and 1000 then
    return jsonb_build_object('status', 'INVALID');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));
  select a.id into v_id from public.network_appeal a where a.decision_id = d.id;
  if found then
    return jsonb_build_object('status', 'ALREADY_FILED', 'appeal_id', v_id);
  end if;
  if pg_catalog.clock_timestamp() > d.decided_at + interval '15 days' then
    return jsonb_build_object('status', 'DEADLINE_PASSED');
  end if;
  insert into public.network_appeal (decision_id, appellant_id, statement) values (d.id, v_uid, btrim(p_statement))
  returning id into v_id;
  return jsonb_build_object('status', 'FILED', 'appeal_id', v_id);
end
$fn$;

-- Pedido de retorno (DR2, A2): só encerramento vigente, a partir de 12 meses da decisão e de 12 meses da última análise.
create function public.request_my_return(p_decision uuid, p_statement text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_now timestamptz;
  d     public.network_decision%rowtype;
  v_id  uuid;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  select * into d from public.network_decision x where x.id = p_decision and x.subject_id = v_uid;
  if not found then
    return jsonb_build_object('status', 'NOT_FOUND');
  end if;
  if d.kind <> 'TERMINATION' or public.network_decision_end(d.id) <> 'infinity'::timestamptz then
    return jsonb_build_object('status', 'NOT_ELIGIBLE');
  end if;
  if p_statement is null or char_length(btrim(p_statement)) not between 20 and 1000 then
    return jsonb_build_object('status', 'INVALID');
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ci03c2b-decision:' || d.id::text, 0));
  v_now := pg_catalog.clock_timestamp();
  if exists (select 1 from public.network_return_request q where q.decision_id = d.id and q.status = 'PENDING') then
    return jsonb_build_object('status', 'ALREADY_PENDING');
  end if;
  if v_now < d.decided_at + interval '12 months'
     or exists (select 1 from public.network_return_request q
                 where q.decision_id = d.id and q.reviewed_at > v_now - interval '12 months') then
    return jsonb_build_object('status', 'TOO_EARLY');
  end if;
  insert into public.network_return_request (decision_id, requester_id, statement) values (d.id, v_uid, btrim(p_statement))
  returning id into v_id;
  return jsonb_build_object('status', 'REQUESTED', 'request_id', v_id);
end
$fn$;

create function public.mark_my_moderation_notices_read(p_ids uuid[] default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $fn$
#variable_conflict error
declare
  v_uid uuid := auth.uid();
  v_n   integer;
begin
  if v_uid is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';
  end if;
  update public.network_moderation_notice n set read_at = pg_catalog.clock_timestamp()
   where n.recipient_id = v_uid and n.read_at is null and (p_ids is null or n.id = any (p_ids));
  get diagnostics v_n = row_count;
  return jsonb_build_object('status', 'OK', 'marked', v_n);
end
$fn$;

comment on function public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid) is
  'CI-03c-2b (5428): decisão fundamentada; medida restritiva só com revisor elegível; nada automático; só a Rede.';
comment on function public.file_my_appeal(uuid, text) is
  'CI-03c-2b (5428): recurso único por decisão, até 15 dias, em qualquer estado de participação; não suspende a medida.';

-- ---------------------------------------------------------------- privilégios
revoke all on function public.network_append_only_guard() from public;
revoke all on function public.network_append_only_guard() from anon;
revoke all on function public.network_append_only_guard() from authenticated;
revoke all on function public.network_decision_end(uuid) from public;
revoke all on function public.network_decision_end(uuid) from anon;
revoke all on function public.network_decision_end(uuid) from authenticated;
revoke all on function public.network_decision_kind(uuid) from public;
revoke all on function public.network_decision_kind(uuid) from anon;
revoke all on function public.network_decision_kind(uuid) from authenticated;
revoke all on function public.network_restriction_info(uuid) from public;
revoke all on function public.network_restriction_info(uuid) from anon;
revoke all on function public.network_restriction_info(uuid) from authenticated;
revoke all on function public.network_restriction_active(uuid) from public;
revoke all on function public.network_restriction_active(uuid) from anon;
revoke all on function public.network_restriction_active(uuid) from authenticated;
revoke all on function public.network_moderation_conflict(uuid, uuid) from public;
revoke all on function public.network_moderation_conflict(uuid, uuid) from anon;
revoke all on function public.network_moderation_conflict(uuid, uuid) from authenticated;
revoke all on function public.network_reviewer_eligible(uuid, uuid, uuid) from public;
revoke all on function public.network_reviewer_eligible(uuid, uuid, uuid) from anon;
revoke all on function public.network_reviewer_eligible(uuid, uuid, uuid) from authenticated;
revoke all on function public.network_review_access(uuid, uuid) from public;
revoke all on function public.network_review_access(uuid, uuid) from anon;
revoke all on function public.network_review_access(uuid, uuid) from authenticated;
revoke all on function public.network_case_preserved(uuid, timestamptz) from public;
revoke all on function public.network_case_preserved(uuid, timestamptz) from anon;
revoke all on function public.network_case_preserved(uuid, timestamptz) from authenticated;
revoke all on function public.network_sanction_notify(uuid, uuid, text) from public;
revoke all on function public.network_sanction_notify(uuid, uuid, text) from anon;
revoke all on function public.network_sanction_notify(uuid, uuid, text) from authenticated;
revoke all on function public.network_sanction_log(uuid, uuid, uuid, uuid, text, text) from public;
revoke all on function public.network_sanction_log(uuid, uuid, uuid, uuid, text, text) from anon;
revoke all on function public.network_sanction_log(uuid, uuid, uuid, uuid, text, text) from authenticated;
revoke all on function public.network_decision_lift_precautions(uuid, uuid, text) from public;
revoke all on function public.network_decision_lift_precautions(uuid, uuid, text) from anon;
revoke all on function public.network_decision_lift_precautions(uuid, uuid, text) from authenticated;
revoke all on function public.network_sanction_purge() from public;
revoke all on function public.network_sanction_purge() from anon;
revoke all on function public.network_sanction_purge() from authenticated;
revoke all on function public.network_business_due(timestamptz, integer) from public;
revoke all on function public.network_business_due(timestamptz, integer) from anon;
revoke all on function public.network_business_due(timestamptz, integer) from authenticated;
revoke all on function public.network_public_text_issue(uuid, text) from public;
revoke all on function public.network_public_text_issue(uuid, text) from anon;
revoke all on function public.network_public_text_issue(uuid, text) from authenticated;
revoke all on function public.network_terminate_participation(uuid) from public;
revoke all on function public.network_terminate_participation(uuid) from anon;
revoke all on function public.network_terminate_participation(uuid) from authenticated;
revoke all on function public.network_text_norm(text) from public;
revoke all on function public.network_text_norm(text) from anon;
revoke all on function public.network_text_norm(text) from authenticated;
revoke all on function public.moderation_decision_options(uuid) from public;
revoke all on function public.moderation_decision_options(uuid) from anon;
revoke all on function public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid) from public;
revoke all on function public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid) from anon;
revoke all on function public.moderation_list_reviews() from public;
revoke all on function public.moderation_list_reviews() from anon;
revoke all on function public.moderation_review_precaution(uuid, text, text) from public;
revoke all on function public.moderation_review_precaution(uuid, text, text) from anon;
revoke all on function public.moderation_review_appeal(uuid, text, text, text, text) from public;
revoke all on function public.moderation_review_appeal(uuid, text, text, text, text) from anon;
revoke all on function public.moderation_review_return(uuid, text, text, text) from public;
revoke all on function public.moderation_review_return(uuid, text, text, text) from anon;
revoke all on function public.moderation_hold_evidence(uuid, text, text, integer) from public;
revoke all on function public.moderation_hold_evidence(uuid, text, text, integer) from anon;
revoke all on function public.moderation_release_evidence_hold(uuid, text) from public;
revoke all on function public.moderation_release_evidence_hold(uuid, text) from anon;
revoke all on function public.moderation_sanction_indicators() from public;
revoke all on function public.moderation_sanction_indicators() from anon;
revoke all on function public.admin_grant_appeal_reviewer(uuid, text) from public;
revoke all on function public.admin_grant_appeal_reviewer(uuid, text) from anon;
revoke all on function public.admin_revoke_appeal_reviewer(uuid, text) from public;
revoke all on function public.admin_revoke_appeal_reviewer(uuid, text) from anon;
revoke all on function public.list_my_moderation_decisions() from public;
revoke all on function public.list_my_moderation_decisions() from anon;
revoke all on function public.file_my_appeal(uuid, text) from public;
revoke all on function public.file_my_appeal(uuid, text) from anon;
revoke all on function public.request_my_return(uuid, text) from public;
revoke all on function public.request_my_return(uuid, text) from anon;
revoke all on function public.mark_my_moderation_notices_read(uuid[]) from public;
revoke all on function public.mark_my_moderation_notices_read(uuid[]) from anon;
grant execute on function public.moderation_decision_options(uuid) to authenticated;
grant execute on function public.moderation_decide(uuid, text, text, text, text, text, text, integer, uuid) to authenticated;
grant execute on function public.moderation_list_reviews() to authenticated;
grant execute on function public.moderation_review_precaution(uuid, text, text) to authenticated;
grant execute on function public.moderation_review_appeal(uuid, text, text, text, text) to authenticated;
grant execute on function public.moderation_review_return(uuid, text, text, text) to authenticated;
grant execute on function public.moderation_hold_evidence(uuid, text, text, integer) to authenticated;
grant execute on function public.moderation_release_evidence_hold(uuid, text) to authenticated;
grant execute on function public.moderation_sanction_indicators() to authenticated;
grant execute on function public.admin_grant_appeal_reviewer(uuid, text) to authenticated;
grant execute on function public.admin_revoke_appeal_reviewer(uuid, text) to authenticated;
grant execute on function public.list_my_moderation_decisions() to authenticated;
grant execute on function public.file_my_appeal(uuid, text) to authenticated;
grant execute on function public.request_my_return(uuid, text) to authenticated;
grant execute on function public.mark_my_moderation_notices_read(uuid[]) to authenticated;

-- ---------------------------------------------------------------- retenção (pg_cron)
select cron.schedule(
  'network-sanctions-daily-purge',
  '25 4 * * *',
  $cron$ set statement_timeout = '5min'; select public.network_sanction_purge(); $cron$
);

do $post$
begin
  if not exists (select 1 from cron.job j where j.jobname = 'network-sanctions-daily-purge' and j.schedule = '25 4 * * *') then
    raise exception 'POSTCHECK 5428: agendamento ausente';
  end if;
  -- Nenhuma concessão automática de revisão, nenhuma decisão, nenhum aviso (DR3).
  if exists (select 1 from public.network_reviewer) or exists (select 1 from public.network_decision)
     or exists (select 1 from public.network_moderation_notice) then
    raise exception 'POSTCHECK 5428: dado administrativo criado pela migration';
  end if;
  -- A suspensão GLOBAL continua desligada e intocada.
  if public.network_connection_suspended() then
    raise exception 'POSTCHECK 5428: suspensão global ligada';
  end if;
end
$post$;

commit;
