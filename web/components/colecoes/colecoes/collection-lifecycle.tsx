"use client";

import { useRouter } from "next/navigation";
import { useEffect, useId, useRef, useState, useTransition } from "react";
import { AlertTriangle, Archive, ArchiveRestore, Check, CircleAlert, Loader2, RotateCcw, Trash2 } from "lucide-react";
import { archiveCollection, deleteCollection, reactivateCollection, readCollectionDeletion } from "@/app/colecoes/colecoes/actions";
import { Button } from "@/components/ui/button";
import { InlineFeedback } from "@/components/ui/feedback";
import {
  ARCHIVE_EFFECTS,
  DELETED_COLLECTION_KEY,
  type DeleteFailure,
  type DeleteOrigin,
  type DeletionCheck,
  type LifecycleFailure,
  afterDeleteHref,
  deleteEffects,
  deleteFailureMessage,
  deleteFailureRefreshesCheck,
  deletionBlockerMessage,
  deletionBlockers,
  lifecycleFailureMessage,
} from "@/lib/colecoes/collection-lifecycle";
import manageStyles from "./collection-manage.module.css";
import styles from "./collection-lifecycle.module.css";

/**
 * Ciclo de vida da coleção (V1-04, incremento 01) — arquivar e reativar.
 *
 * - `ArchiveCollectionSection`: última seção dos Ajustes. Confirmação no
 *   próprio painel, dizendo o que acontece; só o titular vê os Ajustes e o
 *   banco recusa qualquer outro usuário (5037).
 * - `CollectionLifecycleNotice`: aviso fixo na página da coleção. Arquivada →
 *   explica o modo de consulta e oferece "Reativar coleção" (5038). Fica
 *   montado nos dois estados para, depois de reativar, confirmar o resultado
 *   em vez de a página simplesmente voltar ao normal.
 *
 * Nenhum dos dois toca exemplares, vínculos, fichário ou locais.
 */

export function ArchiveCollectionSection({
  collectionId,
  collectionName,
  onBusyChange,
}: {
  collectionId: string;
  collectionName: string;
  onBusyChange: (busy: boolean) => void;
}) {
  const router = useRouter();
  const [, startRefresh] = useTransition();
  const titleId = useId();
  const [confirming, setConfirming] = useState(false);
  const [busy, setBusy] = useState(false);
  const [failure, setFailure] = useState<LifecycleFailure | null>(null);
  const confirmRef = useRef<HTMLButtonElement>(null);
  const askRef = useRef<HTMLButtonElement>(null);
  const wasConfirming = useRef(false);

  useEffect(() => onBusyChange(busy), [busy, onBusyChange]);

  // Foco acompanha a confirmação: vai para "Arquivar" ao abrir e volta ao botão ao cancelar.
  useEffect(() => {
    if (confirming) confirmRef.current?.focus();
    else if (wasConfirming.current) askRef.current?.focus();
    wasConfirming.current = confirming;
  }, [confirming]);

  const archive = async () => {
    if (busy) return;
    setBusy(true);
    setFailure(null);
    const result = await archiveCollection({ collectionId }).catch(() => ({ ok: false, reason: "unavailable" }) as const);
    if (!result.ok) {
      setBusy(false);
      setFailure(result.reason);
      return;
    }
    // A página volta do servidor em modo de consulta: os Ajustes somem e o aviso
    // de coleção arquivada assume o feedback (com "Reativar").
    startRefresh(() => router.refresh());
  };

  return (
    <section className={styles.zone} aria-labelledby={titleId}>
      <div className={styles.zoneCard}>
        <span className={styles.zoneIcon} aria-hidden="true">
          <Archive className="h-4 w-4" />
        </span>
        <h3 id={titleId} className={styles.zoneTitle}>
          Arquivar coleção
        </h3>
        <p className={styles.zoneText}>
          Tira a coleção da estante sem perder nada. Ela fica disponível para consulta e pode ser reativada quando quiser.
        </p>
        <div className={styles.zoneBody}>
          {!confirming ? (
            <div className={styles.zoneActions}>
              <Button
                ref={askRef}
                className="min-h-11 md:min-h-9"
                onClick={() => {
                  setFailure(null);
                  setConfirming(true);
                }}
              >
                <Archive className="mr-1.5 h-4 w-4" aria-hidden="true" />
                Arquivar coleção
              </Button>
            </div>
          ) : (
            <div className="flex flex-col gap-3" role="group" aria-label="Confirmar arquivamento">
              <p className={manageStyles.confirmText}>
                Arquivar <strong>{collectionName}</strong>?
              </p>
              <ul className={styles.effects}>
                {ARCHIVE_EFFECTS.map((effect) => (
                  <li key={effect}>
                    <Check className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>{effect}</span>
                  </li>
                ))}
              </ul>
              <div aria-live="polite">
                {failure ? <InlineFeedback tone="error">{lifecycleFailureMessage(failure, "archive")}</InlineFeedback> : null}
              </div>
              <div className={styles.zoneActions}>
                <Button ref={confirmRef} className="min-h-11 md:min-h-9" onClick={() => void archive()} disabled={busy} aria-busy={busy || undefined}>
                  {busy ? (
                    <Loader2 className="mr-1.5 h-4 w-4 animate-spin" aria-hidden="true" />
                  ) : (
                    <Archive className="mr-1.5 h-4 w-4" aria-hidden="true" />
                  )}
                  {busy ? "Arquivando…" : "Confirmar arquivamento"}
                </Button>
                <Button
                  variant="ghost"
                  className="min-h-11 md:min-h-9"
                  onClick={() => {
                    setConfirming(false);
                    setFailure(null);
                  }}
                  disabled={busy}
                >
                  Cancelar
                </Button>
              </div>
            </div>
          )}
        </div>
      </div>
    </section>
  );
}

/**
 * Estado arquivado no cabeçalho da coleção (V1-04, ARCHIVED-HEADER-REFINEMENT-02):
 * sem faixa nem card de aviso. O título continua protagonista; ao lado dele, um
 * selo discreto "Arquivada" (com a explicação do modo de consulta para leitores
 * de tela) e, na barra do cabeçalho — no lugar dos Ajustes —, o botão "Reativar".
 */
export function ArchivedBadge() {
  return (
    <span className={styles.archivedBadge}>
      <Archive className="h-3.5 w-3.5" aria-hidden="true" />
      Arquivada
      <span className="sr-only"> — coleção em modo de consulta; cartas, organização e progresso preservados</span>
    </span>
  );
}

export function ReactivateCollectionButton({ collectionId, collectionName }: { collectionId: string; collectionName: string }) {
  const router = useRouter();
  const [refreshing, startRefresh] = useTransition();
  const [busy, setBusy] = useState(false);
  const [failure, setFailure] = useState<LifecycleFailure | null>(null);
  const working = busy || refreshing;

  const reactivate = async () => {
    if (working) return;
    setBusy(true);
    setFailure(null);
    const result = await reactivateCollection({ collectionId }).catch(() => ({ ok: false, reason: "unavailable" }) as const);
    setBusy(false);
    if (!result.ok) {
      setFailure(result.reason);
      return;
    }
    putReactivatedMark(collectionId);
    startRefresh(() => router.refresh());
  };

  return (
    <div className={styles.headerAction}>
      {failure ? (
        <span className={styles.headerError} role="alert">
          {lifecycleFailureMessage(failure, "reactivate")}
        </span>
      ) : null}
      <Button
        variant="outline"
        className="min-h-11 md:min-h-9"
        onClick={() => void reactivate()}
        disabled={working}
        aria-busy={working || undefined}
        aria-label={working ? `Reativando ${collectionName}` : `Reativar ${collectionName}`}
      >
        {working ? (
          <Loader2 className="mr-1.5 h-4 w-4 animate-spin" aria-hidden="true" />
        ) : (
          <ArchiveRestore className="mr-1.5 h-4 w-4" aria-hidden="true" />
        )}
        {working ? "Reativando…" : "Reativar"}
      </Button>
    </div>
  );
}

/**
 * Confirmação discreta depois de reativar, na barra do cabeçalho (ao lado dos
 * Ajustes). A página ativa e a arquivada não têm a mesma árvore, então o
 * resultado atravessa a recarga por um marcador de sessão lido uma vez.
 */
export function ReactivatedStatus({ collectionId }: { collectionId: string }) {
  const [shown, setShown] = useState(false);
  useEffect(() => {
    if (takeReactivatedMark(collectionId)) setShown(true);
  }, [collectionId]);
  return (
    <span className={styles.headerStatus} role="status" aria-live="polite">
      {shown ? (
        <>
          <Check className="h-3.5 w-3.5" aria-hidden="true" />
          Coleção reativada
        </>
      ) : null}
    </span>
  );
}

const REACTIVATED_KEY = "mmkyu:colecao-reativada";

function putReactivatedMark(collectionId: string) {
  try {
    window.sessionStorage.setItem(REACTIVATED_KEY, collectionId);
  } catch {
    // Armazenamento bloqueado: a página reativada continua correta, só sem a confirmação.
  }
}

function takeReactivatedMark(collectionId: string): boolean {
  try {
    if (window.sessionStorage.getItem(REACTIVATED_KEY) !== collectionId) return false;
    window.sessionStorage.removeItem(REACTIVATED_KEY);
    return true;
  } catch {
    return false;
  }
}

// ---------------------------------------------------------------------------
// Excluir coleção vazia (V1-04, correção da lacuna — 5039 `delete_collection`)
// ---------------------------------------------------------------------------

type CheckState = { status: "loading" } | { status: "error"; reason: LifecycleFailure } | { status: "ready"; check: DeletionCheck };

/**
 * Seção "Excluir coleção" — logo abaixo de "Arquivar" nos Ajustes (só o titular
 * vê os Ajustes; o banco recusa qualquer outro usuário).
 *
 * Ao abrir, lê a prévia de elegibilidade (cartas, fichário, fichário compartilhado
 * em uso, participantes). Com bloqueio, explica o porquê e não oferece a ação.
 * Elegível: confirmação no próprio painel, dizendo o que a exclusão faz. A exclusão
 * é a 5039 com a sessão do usuário; a tela só mostra sucesso quando o banco devolve
 * a linha apagada, e então segue para a Biblioteca ou para "Minha coleção" da
 * Pokédex (conforme a origem), que confirma o resultado uma vez.
 */
export function DeleteCollectionSection({
  collectionId,
  collectionName,
  origin,
  onBusyChange,
}: {
  collectionId: string;
  collectionName: string;
  origin: DeleteOrigin;
  onBusyChange: (busy: boolean) => void;
}) {
  const router = useRouter();
  const titleId = useId();
  const textId = useId();
  const reasonsId = useId();
  const [state, setState] = useState<CheckState>({ status: "loading" });
  const [attempt, setAttempt] = useState(0);
  const [confirming, setConfirming] = useState(false);
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [failure, setFailure] = useState<DeleteFailure | null>(null);
  // Ação irreversível: ao abrir a confirmação o foco vai para "Cancelar" (Enter não exclui por engano).
  const cancelRef = useRef<HTMLButtonElement>(null);
  const askRef = useRef<HTMLButtonElement>(null);
  const wasConfirming = useRef(false);

  // Depois de excluir, o painel fica travado até a navegação terminar.
  useEffect(() => onBusyChange(busy || done), [busy, done, onBusyChange]);

  useEffect(() => {
    let alive = true;
    setState({ status: "loading" });
    readCollectionDeletion({ collectionId })
      .then((result) => {
        if (!alive) return;
        setState(result.ok ? { status: "ready", check: result.check } : { status: "error", reason: result.reason });
      })
      .catch(() => alive && setState({ status: "error", reason: "unavailable" }));
    return () => {
      alive = false;
    };
  }, [attempt, collectionId]);

  useEffect(() => {
    if (confirming) cancelRef.current?.focus();
    else if (wasConfirming.current) askRef.current?.focus();
    wasConfirming.current = confirming;
  }, [confirming]);

  const check = state.status === "ready" ? state.check : null;
  const blockers = check ? deletionBlockers(check) : [];
  const eligible = check !== null && blockers.length === 0;
  const target = afterDeleteHref(origin);

  const remove = async () => {
    if (busy || done || !eligible) return;
    setBusy(true);
    setFailure(null);
    const result = await deleteCollection({ collectionId }).catch(() => ({ ok: false, reason: "unavailable" }) as const);
    if (!result.ok) {
      setBusy(false);
      setFailure(result.reason);
      // O banco recusou por um bloqueio que a prévia não via: relê para a tela refletir o banco.
      if (deleteFailureRefreshesCheck(result.reason)) {
        setConfirming(false);
        setAttempt((n) => n + 1);
      }
      return;
    }
    // Sucesso confirmado pelo banco (a linha desta coleção foi apagada).
    setBusy(false);
    setDone(true);
    putDeletedMark(collectionName);
    router.replace(target);
  };

  return (
    <section className={`${styles.zone} ${styles.zoneDanger}`} aria-labelledby={titleId}>
      <div className={`${styles.zoneCard} ${styles.zoneCardDanger}`}>
        <span className={`${styles.zoneIcon} ${styles.zoneIconDanger}`} aria-hidden="true">
          <Trash2 className="h-4 w-4" />
        </span>
        <h3 id={titleId} className={styles.zoneTitle}>
          Excluir coleção
        </h3>
        <p id={textId} className={styles.zoneText}>
          Exclusão definitiva, permitida apenas para coleções vazias — sem cartas e sem fichário digital.
        </p>
        <div className={styles.zoneBody}>
          {done ? (
            <div role="status" aria-live="polite">
              <InlineFeedback tone="success">
                <span>
                  <strong>{collectionName}</strong> foi excluída. Levando você {origin === "pokedex" ? "para Minha coleção" : "para a Biblioteca"}…
                </span>
              </InlineFeedback>
            </div>
          ) : state.status === "loading" ? (
            <p className={styles.checking} role="status">
              <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
              Verificando se a coleção pode ser excluída…
            </p>
          ) : state.status === "error" ? (
            <div className="flex flex-col gap-3">
              <InlineFeedback tone="warning">Não foi possível verificar agora se a coleção pode ser excluída. Nada foi alterado.</InlineFeedback>
              <div className={styles.zoneActions}>
                <Button variant="outline" className="min-h-11 md:min-h-9" onClick={() => setAttempt((n) => n + 1)}>
                  <RotateCcw className="mr-1.5 h-4 w-4" aria-hidden="true" />
                  Tentar de novo
                </Button>
              </div>
            </div>
          ) : !eligible ? (
            <div className="flex flex-col gap-3">
              {failure ? (
                <div aria-live="polite">
                  <InlineFeedback tone="error">{deleteFailureMessage(failure)}</InlineFeedback>
                </div>
              ) : null}
              <ul id={reasonsId} className={styles.blockers} aria-label="Por que não é possível excluir agora">
                {blockers.map((blocker) => (
                  <li key={blocker}>
                    <CircleAlert className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>{deletionBlockerMessage(blocker, check!)}</span>
                  </li>
                ))}
              </ul>
              <div className={styles.zoneActions}>
                <Button variant="outline" className={`min-h-11 md:min-h-9 ${styles.dangerButton}`} disabled aria-describedby={reasonsId}>
                  <Trash2 className="mr-1.5 h-4 w-4" aria-hidden="true" />
                  Excluir coleção
                </Button>
              </div>
            </div>
          ) : !confirming ? (
            <div className="flex flex-col gap-3">
              {failure ? (
                <div aria-live="polite">
                  <InlineFeedback tone="error">{deleteFailureMessage(failure)}</InlineFeedback>
                </div>
              ) : null}
              <div className={styles.zoneActions}>
                <Button
                  ref={askRef}
                  variant="outline"
                  className={`min-h-11 md:min-h-9 ${styles.dangerButton}`}
                  aria-describedby={textId}
                  onClick={() => {
                    setFailure(null);
                    setConfirming(true);
                  }}
                >
                  <Trash2 className="mr-1.5 h-4 w-4" aria-hidden="true" />
                  Excluir coleção
                </Button>
              </div>
            </div>
          ) : (
            <div className="flex flex-col gap-3" role="group" aria-label="Confirmar exclusão">
              <p className={manageStyles.confirmText}>
                Excluir <strong>{collectionName}</strong> definitivamente?
              </p>
              <ul className={`${styles.effects} ${styles.effectsDanger}`}>
                {deleteEffects(check!).map((effect) => (
                  <li key={effect.text} data-kept={effect.kept || undefined}>
                    {effect.kept ? <Check className="h-3.5 w-3.5" aria-hidden="true" /> : <AlertTriangle className="h-3.5 w-3.5" aria-hidden="true" />}
                    <span>{effect.text}</span>
                  </li>
                ))}
              </ul>
              <div aria-live="polite">{failure ? <InlineFeedback tone="error">{deleteFailureMessage(failure)}</InlineFeedback> : null}</div>
              <div className={styles.zoneActions}>
                <Button
                  variant="destructive"
                  className="min-h-11 md:min-h-9"
                  onClick={() => void remove()}
                  disabled={busy || failure === "not_found"}
                  aria-busy={busy || undefined}
                >
                  {busy ? <Loader2 className="mr-1.5 h-4 w-4 animate-spin" aria-hidden="true" /> : <Trash2 className="mr-1.5 h-4 w-4" aria-hidden="true" />}
                  {busy ? "Excluindo…" : "Excluir definitivamente"}
                </Button>
                {failure === "not_found" ? (
                  <Button variant="outline" className="min-h-11 md:min-h-9" onClick={() => router.replace(target)}>
                    {origin === "pokedex" ? "Ir para Minha coleção" : "Ir para a Biblioteca"}
                  </Button>
                ) : (
                  <Button
                    ref={cancelRef}
                    variant="ghost"
                    className="min-h-11 md:min-h-9"
                    onClick={() => {
                      setConfirming(false);
                      setFailure(null);
                    }}
                    disabled={busy}
                  >
                    Cancelar
                  </Button>
                )}
              </div>
            </div>
          )}
        </div>
      </div>
    </section>
  );
}

/**
 * Confirmação na página de destino depois de excluir (Biblioteca, "Minha coleção"
 * da Pokédex ou a coleção para onde ela redireciona). Lida uma vez, como o
 * marcador de "Coleção reativada".
 */
export function DeletedCollectionNotice() {
  const [name, setName] = useState<string | null>(null);
  useEffect(() => {
    setName(takeDeletedMark());
  }, []);
  return (
    <div role="status" aria-live="polite" className={name ? "mb-4" : undefined}>
      {name ? (
        <InlineFeedback tone="success">
          <span>
            Coleção <strong>{name}</strong> excluída. Suas cartas físicas continuam no acervo.
          </span>
        </InlineFeedback>
      ) : null}
    </div>
  );
}

function putDeletedMark(name: string) {
  try {
    window.sessionStorage.setItem(DELETED_COLLECTION_KEY, name);
  } catch {
    // Armazenamento bloqueado: a exclusão segue correta, só sem a confirmação no destino.
  }
}

function takeDeletedMark(): string | null {
  try {
    const value = window.sessionStorage.getItem(DELETED_COLLECTION_KEY);
    if (value === null) return null;
    window.sessionStorage.removeItem(DELETED_COLLECTION_KEY);
    return value.slice(0, 120) || null;
  } catch {
    return null;
  }
}
