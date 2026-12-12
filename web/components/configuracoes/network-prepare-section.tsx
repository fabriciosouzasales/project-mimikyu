"use client";

// CI-01B-3a — Preparar meu perfil na Rede (Configurações), revisão de UX. Três momentos:
//   1. apresentação (proposta de valor, privacidade em uma linha, uma ação);
//   2. formulário focado (apelido + alcance, com prévia ao vivo e exemplo prático do alcance);
//   3. rascunho salvo (privado, não ativo) + pendências em linha compacta.
// CI-01B-3b: depois do rascunho, cartão "Documentos da Rede" (aceite, ciência e declaração, cada um com
// versão) e as ações da participação (ativar, pausar, retomar, sair) pelas funções da 5409. Ativar e
// retomar ficam bloqueados até os documentos estarem aprovados, publicados e registrados
// (network-documents.ts; o servidor repete a checagem). A descoberta segue fechada.
// CI-01-UX-01: fora do formulário, um único cartão com a jornada em três etapas (prepare o perfil →
// confirme a participação → ative), derivada de networkJourney(); a ação fica na etapa atual. Só
// apresentação: as mesmas ações e funções da 5409, sem regra nova.

import { useId, useState, useTransition } from "react";
import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import { AlertCircle, Building2, Check, CheckCircle2, ChevronDown, CircleDashed, CircleDot, Clock, Flag, Globe, Handshake, Layers, Lock, LogOut, Map as MapIcon, MapPin, Pause, PauseCircle, Pencil, Play, Users } from "lucide-react";
import { SettingsCard } from "@/components/configuracoes/settings-card";
import { Alert } from "@/components/ui/alert";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { InlineFeedback } from "@/components/ui/feedback";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { cn } from "@/lib/utils";
import {
  type NetworkErrorCode,
  type NetworkStatus,
  type Reach,
  DEFAULT_REACH,
  NICKNAME_MAX,
  nicknameIssue,
  nicknameMatchesUsername,
} from "@/lib/network/network-core";
import {
  type ChecklistItem,
  type JourneyStepId,
  type JourneyStepState,
  JOURNEY_STAGES,
  JOURNEY_STEPS,
  NICKNAME_ISSUE_MESSAGES,
  PREPARE_REACHES,
  REACH_LABELS,
  buildChecklist,
  journeyLede,
  networkJourney,
  networkPhase,
  reachExample,
  saveErrorField,
  saveErrorMessage,
} from "@/lib/network/network-ui";
import {
  type ParticipationAction,
  ACTIVATION_BLOCK_MESSAGES,
  LEAVE_EFFECTS,
  PARTICIPATION_ACTION_LABELS,
  actionErrorMessage,
  activationBlock,
  participationActions,
} from "@/lib/network/network-documents";
import { DOCUMENT_DATE, NetworkDocumentList } from "@/components/configuracoes/network-documents-card";
import { NetworkWishlistAuthorization } from "@/components/configuracoes/network-wishlist-authorization";
import { Dialog, DialogBody, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import {
  changeNetworkParticipationAction,
  resendConfirmationEmailAction,
  saveNetworkProfileAction,
} from "@/app/configuracoes/network-actions";

type Place = { municipality: string; stateAcronym: string } | null;

const CARD = {
  id: "rede-conexao-inteligente",
  title: "Rede de Conexão Inteligente",
  description: "Encontre colecionadores próximos que têm cartas da sua lista de desejos e complete suas coleções.",
};

const BENEFITS: Array<{ icon: LucideIcon; text: string }> = [
  { icon: Users, text: "Veja quem tem as cartas que faltam na sua coleção" },
  { icon: Layers, text: "Suas cartas só aparecem quando você autorizar" },
  { icon: Handshake, text: "Contato só depois que os dois lados aceitarem" },
];

const ACTION_ICONS: Partial<Record<ParticipationAction, LucideIcon>> = { PAUSE: Pause, RESUME: Play, LEAVE: LogOut };

const REACH_ICONS: Record<Reach, LucideIcon> = { NEIGHBORHOOD: MapPin, CITY: Building2, REGION: MapIcon, STATE: Flag, COUNTRY: Globe };

export function NetworkPrepareSection({
  initialStatus,
  username,
  place,
}: {
  initialStatus: NetworkStatus | null;
  username: string | null;
  place: Place;
}) {
  const ids = useId();
  const [status, setStatus] = useState(initialStatus);
  const [editing, setEditing] = useState(false);
  const [nickname, setNickname] = useState(initialStatus?.nickname ?? "");
  const [reach, setReach] = useState<Reach>(initialStatus?.reach ?? DEFAULT_REACH);
  const [touched, setTouched] = useState(false);
  const [serverError, setServerError] = useState<NetworkErrorCode | null>(null);
  const [pending, startTransition] = useTransition();
  const [actionPending, startAction] = useTransition();
  const [runningAction, setRunningAction] = useState<ParticipationAction | null>(null);
  const [actionResult, setActionResult] = useState<{ tone: "success" | "error"; text: string } | null>(null);
  const [confirmLeave, setConfirmLeave] = useState(false);

  const phase = networkPhase(status);
  if (!status || phase === "unavailable") {
    return (
      <SettingsCard {...CARD}>
        <Alert variant="warning">A Rede está indisponível no momento. Tente novamente mais tarde.</Alert>
      </SettingsCard>
    );
  }

  const issue = nicknameIssue(nickname);
  const fieldError =
    serverError && saveErrorField(serverError) === "nickname"
      ? saveErrorMessage(serverError)
      : touched && issue
        ? NICKNAME_ISSUE_MESSAGES[issue]
        : null;
  const generalError = serverError && saveErrorField(serverError) !== "nickname" ? saveErrorMessage(serverError) : null;
  const sameAsUsername = !issue && !!username && nicknameMatchesUsername(nickname, username);
  const reachOptions: Reach[] = (PREPARE_REACHES as readonly Reach[]).includes(reach) ? [...PREPARE_REACHES] : [...PREPARE_REACHES, reach];

  function openEditor() {
    setNickname(status?.nickname ?? "");
    setReach(status?.reach ?? DEFAULT_REACH);
    setTouched(false);
    setServerError(null);
    setActionResult(null);
    setEditing(true);
  }

  function updateStatus(next: NetworkStatus) {
    setStatus(next);
    setActionResult(null);
  }

  function runAction(action: ParticipationAction) {
    setActionResult(null);
    setRunningAction(action);
    startAction(async () => {
      const result = await changeNetworkParticipationAction(action);
      setRunningAction(null);
      setConfirmLeave(false);
      if (result.ok) {
        setStatus(result.status);
        setActionResult({ tone: "success", text: PARTICIPATION_ACTION_LABELS[action].done });
      } else {
        setActionResult({ tone: "error", text: actionErrorMessage(result.error) });
      }
    });
  }

  function submit(event: React.FormEvent) {
    event.preventDefault();
    setTouched(true);
    setServerError(null);
    if (issue) return;
    startTransition(async () => {
      const result = await saveNetworkProfileAction(nickname, reach);
      if (result.ok) {
        setStatus(result.status);
        setEditing(false);
        setActionResult({ tone: "success", text: "Perfil salvo." });
      } else {
        setServerError(result.error);
      }
    });
  }

  // ---- 2. formulário focado ----
  if (editing) {
    return (
      <form onSubmit={submit} noValidate aria-labelledby={`${ids}-form-title`}>
        <SettingsCard
          {...CARD}
          footer="Nada fica visível enquanto a Rede não abrir."
          action={
            <>
              <Button type="button" variant="ghost" size="sm" disabled={pending} onClick={() => setEditing(false)}>
                Cancelar
              </Button>
              <Button type="submit" size="sm" disabled={pending || (touched && !!issue)}>
                {pending ? "Salvando…" : "Salvar perfil"}
              </Button>
            </>
          }
        >
        <div className="grid gap-6 md:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] md:gap-6">
          <div className="min-w-0 space-y-6">
            <div>
              <h3 id={`${ids}-form-title`} className="text-base font-semibold text-foreground">
                Como você quer aparecer na Rede
              </h3>
              <p className="mt-1 text-sm text-muted-foreground">Dá para mudar depois.</p>
            </div>

            <div className="max-w-md space-y-1.5">
              <Label htmlFor={`${ids}-nick`}>Apelido</Label>
              <Input
                id={`${ids}-nick`}
                value={nickname}
                maxLength={NICKNAME_MAX}
                autoComplete="off"
                spellCheck={false}
                placeholder="Ex.: Ash da Pallet"
                invalid={!!fieldError}
                aria-describedby={`${ids}-nick-hint${fieldError ? ` ${ids}-nick-error` : ""}`}
                onChange={(e) => {
                  setNickname(e.target.value);
                  if (serverError && saveErrorField(serverError) === "nickname") setServerError(null);
                }}
                onBlur={() => setTouched(true)}
              />
              {fieldError ? (
                <p id={`${ids}-nick-error`} className="text-xs font-medium text-destructive dark:text-destructive-foreground">
                  {fieldError}
                </p>
              ) : null}
              <p id={`${ids}-nick-hint`} className="text-xs text-muted-foreground">
                É o nome que outros colecionadores verão. De 3 a 24 caracteres; não precisa ser seu nome de usuário.
              </p>
              {sameAsUsername && (
                <InlineFeedback tone="warning">Igual ao seu nome de usuário: outras pessoas poderão identificar sua conta.</InlineFeedback>
              )}
            </div>

            <fieldset className="space-y-2.5">
              <legend className="text-sm font-medium text-foreground">Até onde você quer encontrar colecionadores</legend>
              <div className="grid gap-2.5">
                {reachOptions.map((r) => {
                  const Icon = REACH_ICONS[r];
                  const selected = reach === r;
                  return (
                    <label
                      key={r}
                      className={cn(
                        "relative flex cursor-pointer flex-col gap-1.5 rounded-xl border px-3.5 py-3 transition-colors",
                        "has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-ring",
                        selected ? "border-primary bg-primary/[0.06]" : "border-border/70 hover:border-border hover:bg-surface-muted/40",
                      )}
                    >
                      <input
                        type="radio"
                        name={`${ids}-reach`}
                        value={r}
                        checked={selected}
                        onChange={() => setReach(r)}
                        className="sr-only"
                      />
                      <span className="flex items-center justify-between gap-2">
                        <span className="flex items-center gap-2 text-sm font-medium text-foreground">
                          <Icon className={cn("h-4 w-4", selected ? "text-primary" : "text-muted-foreground")} aria-hidden="true" />
                          {REACH_LABELS[r].title}
                        </span>
                        <span
                          className={cn(
                            "flex h-4 w-4 shrink-0 items-center justify-center rounded-full border",
                            selected ? "border-primary bg-primary text-primary-foreground" : "border-control-border",
                          )}
                          aria-hidden="true"
                        >
                          {selected && <Check className="h-3 w-3" strokeWidth={3} />}
                        </span>
                      </span>
                      <span className="text-xs leading-relaxed text-muted-foreground">{reachExample(r, place)}</span>
                    </label>
                  );
                })}
              </div>
              <p className="flex items-center gap-1.5 text-xs text-muted-foreground">
                <Lock className="h-3 w-3 shrink-0" aria-hidden="true" />
                Endereço, CEP e distância exata nunca aparecem.
              </p>
            </fieldset>

            {generalError && <InlineFeedback tone="error">{generalError}</InlineFeedback>}
          </div>

          <div className="min-w-0 space-y-2 md:pt-1">
            <p className="text-xs font-medium text-muted-foreground">Prévia</p>
            <PreviewCard nickname={nickname} reach={reach} place={place} />
          </div>
        </div>

        </SettingsCard>
      </form>
    );
  }

  // ---- jornada em três etapas (CI-01-UX-01) ----
  const journey = networkJourney(status);
  const stage = JOURNEY_STAGES[journey.stage];
  const block = activationBlock(status);
  const actions = participationActions(status.persistedStatus);
  const blockId = `${ids}-block`;
  const intro = phase === "intro";
  const StageIcon = journey.stage === "attention" ? AlertCircle : journey.stage === "active" ? CheckCircle2 : journey.stage === "paused" ? PauseCircle : journey.stage === "ready" ? CircleDot : CircleDashed;
  const pendingItems = buildChecklist(status).filter((i) => i.state === "todo");

  const participating = status.persistedStatus === "ACTIVE" || status.persistedStatus === "PAUSED";
  const blockNote =
    block && actions.some((a) => a === "ACTIVATE" || a === "RESUME") ? (
      <p id={blockId} className="text-xs text-muted-foreground">
        {ACTIVATION_BLOCK_MESSAGES[block]}
      </p>
    ) : null;
  const actionButtons = actions.map((a) => {
    const gated = a === "ACTIVATE" || a === "RESUME";
    const disabled = actionPending || (gated && block !== null);
    const label = runningAction === a ? PARTICIPATION_ACTION_LABELS[a].pending : PARTICIPATION_ACTION_LABELS[a].label;
    const Icon = ACTION_ICONS[a];
    return (
      <Button
        key={a}
        type="button"
        // Hierarquia: ativar/retomar = principal (dourado); pausar = intermediária (contorno dourado);
        // sair = saída. Claro: contorno e leve preenchimento no --destructive (texto ≈ 4,5:1).
        // Escuro: o --destructive é escuro demais para texto/borda (6 64% 20%), então o botão vira
        // preenchido nesse tom com texto --destructive-foreground (≈ 11:1) e borda clara discreta.
        variant={gated ? "default" : a === "PAUSE" ? "outline-primary" : "outline"}
        size={participating ? "default" : "sm"}
        className={cn(
          a === "LEAVE" &&
            "border-destructive/60 bg-destructive/[0.08] text-destructive hover:border-destructive hover:bg-destructive/15 dark:border-destructive-foreground/30 dark:bg-destructive dark:text-destructive-foreground dark:hover:border-destructive-foreground/50 dark:hover:bg-destructive/80",
        )}
        disabled={disabled}
        aria-describedby={gated && block ? blockId : undefined}
        onClick={() => (a === "LEAVE" ? setConfirmLeave(true) : runAction(a))}
      >
        {Icon && <Icon className="h-4 w-4" aria-hidden="true" />}
        {label}
      </Button>
    );
  });

  const stepBody: Record<JourneyStepId, React.ReactNode> = {
    profile:
      journey.steps[0]!.state === "done" ? (
        <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-2">
          <p className="min-w-0 text-sm text-muted-foreground">
            <span className="font-medium text-foreground">{status.nickname}</span>
            {" · "}
            {REACH_LABELS[status.reach ?? DEFAULT_REACH].title}
            {place && ` · ${place.municipality} (${place.stateAcronym})`}
          </p>
          <Button type="button" variant="ghost" size="sm" onClick={openEditor} disabled={actionPending}>
            <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
            Editar perfil
          </Button>
        </div>
      ) : (
        <div className="grid gap-4 sm:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] sm:items-start">
          <div className="min-w-0 space-y-3">
            {intro ? (
              <>
                <p className="text-sm text-muted-foreground">Escolha o apelido que outros colecionadores verão e até onde você quer encontrá-los.</p>
                <Button type="button" size="sm" onClick={openEditor}>
                  {status.status === "LEFT" ? "Preparar meu perfil novamente" : "Criar meu perfil na Rede"}
                </Button>
              </>
            ) : (
              <div className="space-y-1.5 text-sm text-muted-foreground">
                {pendingItems.map((item) => (
                  <PendingAction key={item.id} item={item} onEditProfile={openEditor} />
                ))}
              </div>
            )}
          </div>
          <div className="hidden min-w-0 sm:block" aria-hidden="true">
            <PreviewCard nickname={status.nickname ?? ""} reach={status.reach ?? DEFAULT_REACH} place={place} />
          </div>
        </div>
      ),
    documents:
      journey.steps[1]!.state === "upcoming" ? (
        <p className="text-sm text-muted-foreground">{JOURNEY_STEPS.documents.upcoming}</p>
      ) : journey.steps[1]!.state === "done" ? (
        <details className="group">
          <summary className="flex cursor-pointer list-none flex-wrap items-center justify-between gap-x-4 gap-y-1 text-sm text-muted-foreground [&::-webkit-details-marker]:hidden">
            <span>Termos aceitos, Política lida e maioridade declarada.</span>
            <span className="flex items-center gap-1 font-medium text-primary-ink">
              <span className="group-open:hidden">Ver registros</span>
              <span className="hidden group-open:inline">Ocultar registros</span>
              <ChevronDown className="h-3.5 w-3.5 transition-transform group-open:rotate-180 motion-reduce:transition-none" aria-hidden="true" />
            </span>
          </summary>
          <div className="mt-3">
            <NetworkDocumentList status={status} onStatus={updateStatus} />
          </div>
        </details>
      ) : (
        <div className="space-y-2.5">
          <p className="text-sm text-muted-foreground">
            Leia cada texto e confirme. São três registros separados, cada um com a versão e a data.
          </p>
          <NetworkDocumentList status={status} onStatus={updateStatus} />
        </div>
      ),
    activation:
      journey.steps[2]!.state === "upcoming" ? (
        <p className="text-sm text-muted-foreground">{JOURNEY_STEPS.activation.upcoming}</p>
      ) : participating ? (
        // Participando ou pausada: só o estado aqui; as ações vão para a base do cartão.
        <div className="space-y-1.5">
          <p className="text-sm text-muted-foreground">
            {status.persistedStatus === "ACTIVE"
              ? `Ativa${status.activatedAt ? ` desde ${DOCUMENT_DATE.format(new Date(status.activatedAt))}` : ""}.`
              : `Pausada${status.pausedAt ? ` desde ${DOCUMENT_DATE.format(new Date(status.pausedAt))}` : ""}.`}
          </p>
          {blockNote}
        </div>
      ) : (
        <div className="space-y-3">
          <p className="text-sm text-muted-foreground">
            {status.discoveryOpen
              ? "Ativar é voluntário. Com a participação ativa, seu apelido pode aparecer para outros participantes em oportunidades de troca. Você pode pausar ou sair quando quiser."
              : "Ativar é voluntário. A descoberta ainda está fechada: mesmo ativa, ninguém vê seu perfil até ela abrir. Você pode pausar ou sair quando quiser."}
          </p>
          <div className="flex flex-wrap items-center gap-2">{actionButtons}</div>
          {blockNote}
        </div>
      ),
  };

  return (
    <>
      <SettingsCard
        {...CARD}
        badge={<Badge variant={stage.tone}>{stage.badge}</Badge>}
        footer={
          <span className="flex items-center gap-1.5">
            <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            {intro
              ? "Opcional e começa desligada. Endereço e CEP nunca aparecem."
              : status.discoveryOpen
                ? "Só o apelido e a região aproximada aparecem para outros participantes. Endereço e CEP nunca aparecem."
                : "Descoberta fechada: ninguém vê seu perfil por enquanto. Endereço e CEP nunca aparecem."}
          </span>
        }
        action={participating && actions.length > 0 ? <>{actionButtons}</> : undefined}
      >
        <div aria-live="polite">
          <p className="flex items-center gap-2 text-base font-semibold text-foreground">
            <StageIcon
              className={cn(
                "h-5 w-5 shrink-0",
                journey.stage === "attention" ? "text-warning" : journey.stage === "active" ? "text-success" : journey.stage === "ready" ? "text-primary" : "text-muted-foreground",
              )}
              aria-hidden="true"
            />
            {stage.headline}
          </p>
          <p className="mt-1.5 text-sm text-muted-foreground">{journeyLede(journey, status)}</p>
          {actionResult && (
            <div className="mt-3">
              <InlineFeedback tone={actionResult.tone}>{actionResult.text}</InlineFeedback>
            </div>
          )}
        </div>

        {intro && (
          <ul className="mt-4 grid gap-2.5 sm:grid-cols-3">
            {BENEFITS.map(({ icon: Icon, text }) => (
              <li key={text} className="flex items-start gap-2.5 text-sm text-foreground">
                <span className="mt-0.5 flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-primary/10 text-primary" aria-hidden="true">
                  <Icon className="h-3.5 w-3.5" />
                </span>
                {text}
              </li>
            ))}
          </ul>
        )}

        <ol className="mt-5 border-t border-border/60 pt-5" aria-label="Etapas para participar da Rede">
          {journey.steps.map((step, index) => (
            <JourneyStep
              key={step.id}
              id={step.id === "documents" ? "documentos-da-rede" : undefined}
              number={index + 1}
              title={JOURNEY_STEPS[step.id].title}
              state={step.state}
              isCurrent={journey.current === step.id}
              last={index === journey.steps.length - 1}
            >
              {stepBody[step.id]}
            </JourneyStep>
          ))}
        </ol>

        {participating ? <NetworkWishlistAuthorization status={status} onStatus={updateStatus} /> : null}
      </SettingsCard>

      <Dialog open={confirmLeave} onOpenChange={(open) => !actionPending && setConfirmLeave(open)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle className="text-base font-semibold">Sair da Rede?</DialogTitle>
            <DialogDescription className="text-sm">Você pode voltar depois com uma nova adesão.</DialogDescription>
          </DialogHeader>
          <DialogBody>
            <ul className="list-disc space-y-1.5 pl-5 text-sm text-muted-foreground">
              {LEAVE_EFFECTS.map((e) => (
                <li key={e}>{e}</li>
              ))}
            </ul>
          </DialogBody>
          <DialogFooter>
            <Button type="button" variant="ghost" size="sm" disabled={actionPending} onClick={() => setConfirmLeave(false)}>
              Continuar participando
            </Button>
            <Button type="button" variant="destructive" size="sm" disabled={actionPending} onClick={() => runAction("LEAVE")}>
              {runningAction === "LEAVE" ? PARTICIPATION_ACTION_LABELS.LEAVE.pending : "Sair da Rede"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </>
  );
}

const STEP_STATUS_LABEL: Record<JourneyStepState, string | null> = {
  done: "Concluída",
  current: "Próxima ação",
  waiting: "Aguardando publicação",
  upcoming: null,
};

/** Uma etapa da jornada: marcador numerado ligado ao próximo, título com estado e o conteúdo da etapa. */
function JourneyStep({
  id,
  number,
  title,
  state,
  isCurrent,
  last,
  children,
}: {
  id?: string;
  number: number;
  title: string;
  state: JourneyStepState;
  isCurrent: boolean;
  last: boolean;
  children: React.ReactNode;
}) {
  const label = STEP_STATUS_LABEL[state];
  return (
    <li id={id} className="relative scroll-mt-24 flex gap-3.5 pb-6 last:pb-0 sm:gap-4" aria-current={isCurrent ? "step" : undefined}>
      {!last && (
        <span
          className={cn("absolute left-[13px] top-8 bottom-1 w-px", state === "done" ? "bg-success/40" : "bg-border")}
          aria-hidden="true"
        />
      )}
      <span
        className={cn(
          "relative flex h-7 w-7 shrink-0 items-center justify-center rounded-full border text-xs font-semibold tabular-nums",
          state === "done" && "border-success/40 bg-success/10 text-success",
          state === "current" && "border-primary bg-primary text-primary-foreground shadow-[0_0_0_4px] shadow-primary/15",
          state === "waiting" && "border-border bg-surface-muted text-muted-foreground",
          state === "upcoming" && "border-border bg-surface text-muted-foreground",
        )}
        aria-hidden="true"
      >
        {state === "done" ? <Check className="h-3.5 w-3.5" strokeWidth={3} /> : state === "waiting" ? <Clock className="h-3.5 w-3.5" /> : number}
      </span>
      <div className="min-w-0 flex-1 pt-0.5">
        <h3 className="flex flex-wrap items-baseline gap-x-2.5 gap-y-0.5">
          <span className={cn("text-sm font-semibold", state === "upcoming" ? "text-muted-foreground" : "text-foreground")}>
            <span className="sr-only">{`Etapa ${number}: `}</span>
            {title}
          </span>
          {label && (
            <span
              className={cn(
                "text-xs font-medium",
                state === "done" ? "text-success" : state === "current" ? "text-primary-ink" : "text-muted-foreground",
              )}
            >
              {label}
            </span>
          )}
        </h3>
        <div className="mt-2">{children}</div>
      </div>
    </li>
  );
}


/** Como outros participantes verão o titular: só apelido, município/UF e alcance (§5.2). */
function PreviewCard({
  nickname,
  reach,
  place,
  decorative = false,
}: {
  nickname: string;
  reach: Reach;
  place: Place;
  decorative?: boolean;
}) {
  const name = nickname.trim() || "Seu apelido";
  const initial = nickname.trim() ? nickname.trim().charAt(0).toUpperCase() : "?";
  return (
    <div
      className={cn(
        "rounded-xl border border-border/70 bg-surface-muted/40 p-4",
        decorative && "opacity-90",
      )}
    >
      <div className="flex min-w-0 items-center gap-3">
        <span
          className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-primary/10 text-base font-semibold text-primary ring-2 ring-primary/30"
          aria-hidden="true"
        >
          {initial}
        </span>
        <div className="min-w-0">
          <p className={cn("truncate text-sm font-semibold", nickname.trim() ? "text-foreground" : "text-muted-foreground")}>{name}</p>
          <p className="flex items-center gap-1 truncate text-xs text-muted-foreground">
            <MapPin className="h-3 w-3 shrink-0" aria-hidden="true" />
            {place ? `${place.municipality} (${place.stateAcronym})` : "Sua cidade"}
          </p>
        </div>
      </div>
      <div className="mt-3 flex items-center justify-between gap-2 border-t border-border/60 pt-3 text-xs">
        <span className="text-muted-foreground">Encontra colecionadores em</span>
        <span className="font-medium text-foreground">{REACH_LABELS[reach].title}</span>
      </div>
    </div>
  );
}

function PendingAction({ item, onEditProfile }: { item: ChecklistItem; onEditProfile: () => void }) {
  if (item.id === "location") {
    return (
      <p>
        {item.title}.{" "}
        <Link href="/perfil#onde-voce-coleciona" className="font-medium text-primary underline-offset-4 hover:underline">
          Informar localização
        </Link>
      </p>
    );
  }
  if (item.id === "email") return <ResendEmail />;
  if (item.id === "profile") {
    return (
      <p>
        {item.title}.{" "}
        <button type="button" onClick={onEditProfile} className="font-medium text-primary underline-offset-4 hover:underline">
          Definir agora
        </button>
      </p>
    );
  }
  if (item.id === "documents") {
    return (
      <p>
        {item.title}.{" "}
        <a href="#documentos-da-rede" className="font-medium text-primary underline-offset-4 hover:underline">
          Ver documentos
        </a>
      </p>
    );
  }
  return <p>{item.title}.</p>;
}

function ResendEmail() {
  const [pending, startTransition] = useTransition();
  const [result, setResult] = useState<"sent" | "limit" | "error" | null>(null);
  return (
    <p aria-live="polite">
      Confirme seu e-mail pelo link que enviamos.{" "}
      {result === "sent" ? (
        <span className="text-foreground">Novo link enviado.</span>
      ) : (
        <button
          type="button"
          disabled={pending}
          className="font-medium text-primary underline-offset-4 hover:underline disabled:opacity-60"
          onClick={() =>
            startTransition(async () => {
              const r = await resendConfirmationEmailAction();
              setResult(r.ok || r.error === "ALREADY_CONFIRMED" ? "sent" : r.error === "RATE_LIMITED" ? "limit" : "error");
            })
          }
        >
          {pending ? "Enviando…" : "Reenviar"}
        </button>
      )}
      {result === "limit" && <span> Aguarde alguns minutos antes de pedir outro envio.</span>}
      {result === "error" && <span> Não foi possível enviar agora.</span>}
    </p>
  );
}
