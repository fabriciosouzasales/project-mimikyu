"use client";

// CI-01B-3a — Preparar meu perfil na Rede (Configurações), revisão de UX. Três momentos:
//   1. apresentação (proposta de valor, privacidade em uma linha, uma ação);
//   2. formulário focado (apelido + alcance, com prévia ao vivo e exemplo prático do alcance);
//   3. rascunho salvo (privado, não ativo) + pendências em linha compacta.
// CI-01B-3b: depois do rascunho, cartão "Documentos da Rede" (aceite, ciência e declaração, cada um com
// versão) e as ações da participação (ativar, pausar, retomar, sair) pelas funções da 5409. Ativar e
// retomar ficam bloqueados até os documentos estarem aprovados, publicados e registrados
// (network-documents.ts; o servidor repete a checagem). A descoberta segue fechada.

import { useId, useState, useTransition } from "react";
import Link from "next/link";
import type { LucideIcon } from "lucide-react";
import { Building2, Check, CheckCircle2, Clock, Flag, Globe, Handshake, Layers, Lock, Map as MapIcon, MapPin, Pencil, Users } from "lucide-react";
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
  NICKNAME_ISSUE_MESSAGES,
  PREPARE_REACHES,
  REACH_LABELS,
  buildChecklist,
  STATUS_BADGES,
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
import { NetworkDocumentsCard } from "@/components/configuracoes/network-documents-card";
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
  const [justSaved, setJustSaved] = useState(false);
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
  const badge = <Badge variant="outline">{STATUS_BADGES[status.status]}</Badge>;
  const reachOptions: Reach[] = (PREPARE_REACHES as readonly Reach[]).includes(reach) ? [...PREPARE_REACHES] : [...PREPARE_REACHES, reach];

  function openEditor() {
    setNickname(status?.nickname ?? "");
    setReach(status?.reach ?? DEFAULT_REACH);
    setTouched(false);
    setServerError(null);
    setJustSaved(false);
    setActionResult(null);
    setEditing(true);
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
        setJustSaved(false);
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
        setJustSaved(true);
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
          badge={badge}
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

  // ---- 1. apresentação ----
  if (phase === "intro") {
    return (
      <SettingsCard
        {...CARD}
        badge={badge}
        footer={
          <span className="flex items-center gap-1.5">
            <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            Opcional e começa desligado. Endereço e CEP nunca aparecem.
          </span>
        }
        action={
          <Button type="button" size="sm" onClick={openEditor}>
            {status.status === "LEFT" ? "Preparar meu perfil novamente" : "Criar meu perfil na Rede"}
          </Button>
        }
      >
        <div className="grid gap-5 sm:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] sm:items-center">
          <ul className="space-y-2.5">
            {BENEFITS.map(({ icon: Icon, text }) => (
              <li key={text} className="flex items-start gap-2.5 text-sm text-foreground">
                <span className="mt-0.5 flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-primary/10 text-primary" aria-hidden="true">
                  <Icon className="h-3.5 w-3.5" />
                </span>
                {text}
              </li>
            ))}
          </ul>
          <div className="hidden min-w-0 sm:block" aria-hidden="true">
            <PreviewCard nickname="" reach={DEFAULT_REACH} place={place} />
          </div>
        </div>
        {actionResult ? (
          <div className="mt-4" aria-live="polite">
            <InlineFeedback tone={actionResult.tone}>{actionResult.text}</InlineFeedback>
          </div>
        ) : (
          <p className="mt-4 text-xs text-muted-foreground">A Rede abre em breve. Deixe seu perfil pronto agora.</p>
        )}
      </SettingsCard>
    );
  }

  // ---- 3. rascunho salvo ou participação + documentos (CI-01B-3b) ----
  const checklist = buildChecklist(status);
  const block = activationBlock(status);
  const actions = participationActions(status.persistedStatus);
  const blockId = `${ids}-block`;
  const participating = phase === "participant";
  const headline = justSaved
    ? "Perfil salvo"
    : status.status === "ACTIVE"
      ? "Você participa da Rede"
      : status.status === "PAUSED"
        ? "Participação pausada"
        : status.status === "REQUIRES_ATTENTION"
          ? "Sua participação requer atenção"
          : "Seu perfil na Rede está pronto";
  const lede =
    status.status === "ACTIVE"
      ? "A descoberta ainda está fechada: ninguém vê seu perfil por enquanto. Você será avisado quando ela abrir."
      : status.status === "PAUSED"
        ? "Você não aparece para ninguém enquanto estiver pausado. Suas escolhas continuam guardadas."
        : status.status === "REQUIRES_ATTENTION"
          ? "Um documento foi atualizado ou falta um requisito. Enquanto isso, você não aparece na Rede."
          : block === "DOCUMENTS_IN_REVIEW"
            ? "Você poderá ativá-lo quando os documentos da Rede forem publicados."
            : "Registre os documentos abaixo e ative quando quiser.";
  const footerText =
    block && actions.some((a) => a === "ACTIVATE" || a === "RESUME")
      ? ACTIVATION_BLOCK_MESSAGES[block]
      : participating
        ? "Descoberta fechada: ninguém vê seu perfil por enquanto."
        : "Privado e ainda não ativo: ninguém pode ver seu perfil.";

  return (
    <>
      <SettingsCard
        {...CARD}
        badge={badge}
        footer={
          <span id={blockId} className="flex items-center gap-1.5">
            <Lock className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            {footerText}
          </span>
        }
        action={
          <>
            <Button type="button" variant="ghost" size="sm" onClick={openEditor} disabled={actionPending}>
              <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
              Editar
            </Button>
            {actions.map((a) => {
              const gated = a === "ACTIVATE" || a === "RESUME";
              const disabled = actionPending || (gated && block !== null);
              const label = runningAction === a ? PARTICIPATION_ACTION_LABELS[a].pending : PARTICIPATION_ACTION_LABELS[a].label;
              return (
                <Button
                  key={a}
                  type="button"
                  size="sm"
                  variant={gated ? "default" : a === "LEAVE" ? "ghost" : "outline"}
                  disabled={disabled}
                  aria-describedby={gated && block ? blockId : undefined}
                  onClick={() => (a === "LEAVE" ? setConfirmLeave(true) : runAction(a))}
                >
                  {label}
                </Button>
              );
            })}
          </>
        }
      >
        <div className="grid gap-5 sm:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] sm:items-center">
          <div className="min-w-0" aria-live="polite">
            <p className="flex items-center gap-2 text-base font-semibold text-foreground">
              <CheckCircle2
                className={cn("h-5 w-5 shrink-0", status.status === "REQUIRES_ATTENTION" ? "text-warning" : "text-success")}
                aria-hidden="true"
              />
              {headline}
            </p>
            <p className="mt-1.5 text-sm text-muted-foreground">{lede}</p>
            {actionResult && (
              <div className="mt-3">
                <InlineFeedback tone={actionResult.tone}>{actionResult.text}</InlineFeedback>
              </div>
            )}
          </div>
          <PreviewCard nickname={status.nickname ?? ""} reach={status.reach ?? DEFAULT_REACH} place={place} />
        </div>
        <div className="mt-5">
          <CompactChecklist items={checklist} onEditProfile={openEditor} />
        </div>
      </SettingsCard>

      <NetworkDocumentsCard
        status={status}
        onStatus={(next) => {
          setStatus(next);
          setActionResult(null);
        }}
      />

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

function CompactChecklist({ items, onEditProfile }: { items: ChecklistItem[]; onEditProfile: () => void }) {
  const ids = useId();
  const todo = items.filter((i) => i.state === "todo");
  const waiting = items.some((i) => i.state === "waiting");
  return (
    <section aria-labelledby={`${ids}-title`} className="border-t border-border/60 pt-4">
      <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
        <h3 id={`${ids}-title`} className="text-xs font-semibold uppercase tracking-wide text-muted-foreground">
          Para ativar
        </h3>
        <ul className="flex flex-wrap items-center gap-x-4 gap-y-1.5">
          {items.map((item) => (
            <li key={item.id} className="flex items-center gap-1.5 text-sm" title={item.detail}>
              {item.state === "done" ? (
                <Check className="h-3.5 w-3.5 text-success" strokeWidth={3} aria-hidden="true" />
              ) : item.state === "waiting" ? (
                <Clock className="h-3.5 w-3.5 text-muted-foreground" aria-hidden="true" />
              ) : (
                <span className="h-2 w-2 rounded-full bg-primary" aria-hidden="true" />
              )}
              <span className={item.state === "done" ? "text-muted-foreground" : "text-foreground"}>{item.short}</span>
              <span className="sr-only">
                {item.state === "done" ? ": concluído" : item.state === "waiting" ? ": em preparação pelo MMKYU" : ": pendente"}
              </span>
            </li>
          ))}
        </ul>
      </div>
      {(todo.length > 0 || waiting) && (
        <div className="mt-2 space-y-1.5 text-xs text-muted-foreground">
          {todo.map((item) => (
            <PendingAction key={item.id} item={item} onEditProfile={onEditProfile} />
          ))}
          {waiting && <p>Os documentos da Rede estão em revisão. A ativação será liberada aqui quando forem publicados.</p>}
        </div>
      )}
    </section>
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
