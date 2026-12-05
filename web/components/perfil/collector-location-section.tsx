"use client";

// CI-01A — "Onde você coleciona" em Meu perfil. Localização privada do colecionador:
// país (Brasil), estado, município (lista oficial do IBGE), CEP e bairro, todos obrigatórios para
// salvar; nada é exposto a outras pessoas. O CEP confere e sugere estado, município e bairro, mas
// nunca sobrescreve uma escolha da pessoa sem avisar.

import { useActionState, useEffect, useId, useMemo, useRef, useState, useTransition } from "react";
import { Loader2, MapPin, Pencil, ShieldCheck, Trash2 } from "lucide-react";
import {
  type SaveLocationState,
  clearLocationAction,
  lookupPostalCodeAction,
  saveLocationAction,
  searchMunicipalitiesAction,
} from "@/app/perfil/location-actions";
import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Dialog, DialogBody, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { InlineFeedback } from "@/components/ui/feedback";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select } from "@/components/ui/select";
import { ProfileCard } from "@/components/perfil/profile-card";
import {
  type CollectorLocation,
  type CollectorLocationInitial,
  type MunicipalityOption,
  LOCATION_ERROR_MESSAGES,
  NEIGHBORHOOD_MAX,
  NEIGHBORHOOD_MESSAGES,
  POSTAL_CODE_MESSAGES,
  formatPostalCode,
  normalizeNeighborhood,
  postalCodeDigits,
  validateNeighborhood,
  validatePostalCode,
} from "@/lib/location/location-core";
import { FEDERATIVE_UNITS, federativeUnitByCode } from "@/lib/location/states";
import { cn } from "@/lib/utils";


type Lookup =
  | { state: "idle" }
  | { state: "loading"; digits: string }
  | { state: "found"; digits: string; stateCode: number; municipality: MunicipalityOption | null; neighborhood: string | null }
  | { state: "not_found"; digits: string }
  | { state: "unavailable"; digits: string };

const SAVE_ERROR_MESSAGES: Record<string, string> = {
  ...LOCATION_ERROR_MESSAGES,
  POSTAL_NOT_FOUND: "CEP não encontrado. Confira os números.",
  POSTAL_STATE_MISMATCH: "Este CEP é de outro estado. Confira o CEP ou o estado.",
  POSTAL_MUNICIPALITY_MISMATCH: "Este CEP é de outro município. Confira o CEP ou o município.",
};

const initialSave: SaveLocationState = { status: "idle" };

export function CollectorLocationSection({ initial }: { initial: CollectorLocationInitial }) {
  const [saved, setSaved] = useState<CollectorLocation | null>(initial.status === "ready" ? initial.location : null);
  const [editing, setEditing] = useState(false);
  const [notice, setNotice] = useState<{ tone: "success" | "warning"; text: string } | null>(null);

  return (
    <ProfileCard
      id="onde-voce-coleciona"
      icon={MapPin}
      title="Onde você coleciona"
      description="Servirá, no futuro, para encontrar colecionadores perto de você. Só você vê estas informações."
    >
      <div className="space-y-4">
        {notice && (
          <div aria-live="polite">
            <InlineFeedback tone={notice.tone}>{notice.text}</InlineFeedback>
          </div>
        )}

        {initial.status === "unavailable" ? (
          <Alert variant="warning">
            O cadastro de localização ainda não está disponível. Você pode continuar usando o MMKYU normalmente.
          </Alert>
        ) : initial.status === "error" ? (
          <Alert variant="destructive">Não foi possível carregar sua localização agora. Tente recarregar a página.</Alert>
        ) : editing ? (
          <LocationForm
            initial={saved}
            onCancel={() => setEditing(false)}
            onSaved={(location, postalVerified) => {
              setSaved(location);
              setEditing(false);
              setNotice(
                postalVerified
                  ? { tone: "success", text: "Localização salva." }
                  : { tone: "warning", text: "Localização salva. Não foi possível conferir o CEP no serviço dos Correios agora." },
              );
            }}
          />
        ) : saved ? (
          <LocationSummary
            location={saved}
            onEdit={() => {
              setNotice(null);
              setEditing(true);
            }}
            onCleared={() => {
              setSaved(null);
              setNotice({ tone: "success", text: "Localização removida." });
            }}
          />
        ) : (
          <EmptyLocation
            onAdd={() => {
              setNotice(null);
              setEditing(true);
            }}
          />
        )}

        <p className="flex items-start gap-2 text-xs text-muted-foreground">
          <ShieldCheck className="mt-0.5 h-3.5 w-3.5 shrink-0" aria-hidden="true" />
          Não pedimos rua, número nem localização do aparelho. Estes dados não aparecem em coleções
          compartilhadas, no Dashboard nem para outros colecionadores.
        </p>
      </div>
    </ProfileCard>
  );
}

function EmptyLocation({ onAdd }: { onAdd: () => void }) {
  return (
    <div className="flex flex-col items-start gap-3 rounded-lg border border-dashed border-border px-4 py-5 sm:flex-row sm:items-center sm:justify-between">
      <div className="flex items-start gap-3">
        <MapPin className="mt-0.5 h-5 w-5 shrink-0 text-muted-foreground" aria-hidden="true" />
        <div>
          <p className="text-sm font-medium text-foreground">Você ainda não informou onde coleciona</p>
          <p className="mt-0.5 text-xs text-muted-foreground">
            É opcional e pode ser alterado quando quiser. Nada muda no restante do MMKYU.
          </p>
        </div>
      </div>
      <Button type="button" size="sm" onClick={onAdd}>
        Adicionar localização
      </Button>
    </div>
  );
}

function LocationSummary({
  location,
  onEdit,
  onCleared,
}: {
  location: CollectorLocation;
  onEdit: () => void;
  onCleared: () => void;
}) {
  const [confirming, setConfirming] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [pending, startTransition] = useTransition();

  const rows: Array<[string, string]> = [
    ["País", "Brasil"],
    ["Estado", `${location.stateName} (${location.stateAcronym})`],
    ["Município", location.municipalityName],
    ["CEP", formatPostalCode(location.postalCode)],
    ["Bairro", location.neighborhood],
  ];

  return (
    <div>
      <p className="text-lg font-semibold leading-snug text-foreground">
        {location.neighborhood}
        <span className="font-normal text-muted-foreground">
          {" · "}
          {location.municipalityName} ({location.stateAcronym})
        </span>
      </p>
      <dl className="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-3">
        {rows.map(([label, value]) => (
          <div key={label} className="min-w-0 rounded-xl border border-border/60 bg-surface-muted/50 px-3.5 py-2.5">
            <dt className="text-xs text-muted-foreground">{label}</dt>
            <dd className="mt-0.5 truncate text-sm font-medium text-foreground" title={value}>
              {value}
            </dd>
          </div>
        ))}
      </dl>
      <div className="mt-5 flex flex-wrap items-center justify-end gap-2">
        <Button type="button" variant="ghost" size="sm" onClick={() => setConfirming(true)}>
          <Trash2 className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
          Remover
        </Button>
        <Button type="button" size="sm" onClick={onEdit}>
          <Pencil className="mr-1.5 h-3.5 w-3.5" aria-hidden="true" />
          Editar
        </Button>
      </div>

      <Dialog open={confirming} onOpenChange={(open) => !pending && setConfirming(open)}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Remover sua localização?</DialogTitle>
            <DialogDescription>
              Estado, município, CEP e bairro serão apagados. Suas cartas, coleções e lista de desejos não mudam.
            </DialogDescription>
          </DialogHeader>
          {error && (
            <DialogBody>
              <Alert variant="destructive">{error}</Alert>
            </DialogBody>
          )}
          <DialogFooter>
            <Button type="button" variant="ghost" size="sm" disabled={pending} onClick={() => setConfirming(false)}>
              Cancelar
            </Button>
            <Button
              type="button"
              size="sm"
              disabled={pending}
              onClick={() =>
                startTransition(async () => {
                  setError(null);
                  const result = await clearLocationAction();
                  if (result.ok) {
                    setConfirming(false);
                    onCleared();
                  } else {
                    setError(LOCATION_ERROR_MESSAGES[result.error]);
                  }
                })
              }
            >
              {pending ? "Removendo…" : "Remover localização"}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}

function LocationForm({
  initial,
  onCancel,
  onSaved,
}: {
  initial: CollectorLocation | null;
  onCancel: () => void;
  onSaved: (location: CollectorLocation, postalVerified: boolean) => void;
}) {
  const ids = useId();
  const [stateCode, setStateCode] = useState<number | null>(initial?.stateCode ?? null);
  const [municipality, setMunicipality] = useState<MunicipalityOption | null>(
    initial ? { code: initial.municipalityCode, name: initial.municipalityName } : null,
  );
  const [postalCode, setPostalCode] = useState(initial ? formatPostalCode(initial.postalCode) : "");
  const [neighborhood, setNeighborhood] = useState(initial?.neighborhood ?? "");
  const [autoNote, setAutoNote] = useState<string | null>(null);
  const [touched, setTouched] = useState<Record<string, boolean>>({});
  const [lookup, setLookup] = useState<Lookup>({ state: "idle" });
  const lookupSeq = useRef(0);
  const [state, formAction, saving] = useActionState(saveLocationAction, initialSave);
  const [, startSave] = useTransition();

  // Retorno do servidor: salvo → volta ao resumo; erro → mensagem no campo certo.
  const handledRef = useRef<SaveLocationState | null>(null);
  useEffect(() => {
    if (state === handledRef.current) return;
    handledRef.current = state;
    if (state.status === "saved") onSaved(state.location, state.postalVerified);
  }, [state, onSaved]);

  // Consulta o CEP quando ele fica completo (debounce; resposta antiga é descartada).
  const digits = postalCodeDigits(postalCode);
  useEffect(() => {
    if (digits.length !== 8 || validatePostalCode(digits) !== null) {
      setLookup({ state: "idle" });
      return;
    }
    if (initial && digits === initial.postalCode && lookup.state === "idle") return; // valor já salvo: sem consulta automática
    const seq = ++lookupSeq.current;
    setLookup({ state: "loading", digits });
    const timer = setTimeout(async () => {
      const result = await lookupPostalCodeAction(digits);
      if (seq !== lookupSeq.current) return;
      if (!result.ok) {
        setLookup({ state: "idle" });
        return;
      }
      if (result.kind === "found") {
        setLookup({ state: "found", digits, stateCode: result.stateCode, municipality: result.municipality, neighborhood: result.neighborhood });
      } else {
        setLookup({ state: result.kind, digits });
      }
    }, 300);
    return () => clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [digits]);

  // Sugestões do CEP: definem estado e município e avisam; bairro se vazio ou se o município mudou.
  useEffect(() => {
    if (lookup.state !== "found" || !lookup.municipality) return;
    // CEP é o primeiro campo (decisão do proprietário, CI-01A-FUNCTIONAL-ACCEPTANCE-01): cada CEP
    // encontrado define estado e município; o bairro é preenchido se estiver vazio ou se o município
    // mudou (o anterior era de outro lugar). A pessoa ainda
    // pode corrigir estado/município depois (a conferência avisa se divergirem do CEP).
    if (stateCode !== lookup.stateCode || municipality?.code !== lookup.municipality.code) {
      // Município mudou: o bairro anterior pertencia a outro lugar — usa o do CEP ou pede um novo.
      const municipalityChanged = municipality !== null && municipality.code !== lookup.municipality.code;
      setStateCode(lookup.stateCode);
      setMunicipality(lookup.municipality);
      if (lookup.neighborhood && (municipalityChanged || normalizeNeighborhood(neighborhood) === "")) {
        setNeighborhood(lookup.neighborhood);
        setAutoNote("Estado, município e bairro preenchidos pelo CEP. Confira antes de salvar.");
      } else if (municipalityChanged) {
        setNeighborhood("");
        setAutoNote("Estado e município preenchidos pelo CEP. Informe o bairro.");
      } else {
        setAutoNote("Estado e município preenchidos pelo CEP. Confira antes de salvar.");
      }
    } else if (normalizeNeighborhood(neighborhood) === "" && lookup.neighborhood && lookup.municipality.code === municipality?.code) {
      setNeighborhood(lookup.neighborhood);
      setAutoNote("Bairro sugerido pelo CEP. Confira antes de salvar.");
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [lookup]);

  const postalIssue = validatePostalCode(postalCode);
  const neighborhoodIssue = validateNeighborhood(neighborhood);

  // Conferência do CEP com a seleção atual.
  const postalCheck = useMemo(() => {
    if (lookup.state === "not_found") return "not_found" as const;
    if (lookup.state !== "found") return null;
    if (!lookup.municipality) return "outside_reference" as const;
    if (stateCode !== null && stateCode !== lookup.stateCode) return "state_mismatch" as const;
    if (municipality && municipality.code !== lookup.municipality.code) return "municipality_mismatch" as const;
    return "match" as const;
  }, [lookup, stateCode, municipality]);

  const blockingPostal = postalCheck === "not_found" || postalCheck === "state_mismatch" || postalCheck === "municipality_mismatch";
  const canSave =
    stateCode !== null &&
    municipality !== null &&
    postalIssue === null &&
    neighborhoodIssue === null &&
    lookup.state !== "loading" &&
    !blockingPostal &&
    !saving;

  const serverError = state.status === "error" ? state : null;
  const fieldError = (field: string) => (serverError && serverError.field === field ? SAVE_ERROR_MESSAGES[serverError.error] : null);

  const postalMessage = touched.postalCode && postalIssue ? POSTAL_CODE_MESSAGES[postalIssue] : fieldError("postalCode");
  const neighborhoodMessage = touched.neighborhood && neighborhoodIssue ? NEIGHBORHOOD_MESSAGES[neighborhoodIssue] : fieldError("neighborhood");
  const lookupUf = lookup.state === "found" ? federativeUnitByCode(lookup.stateCode) : null;

  function applyLookupLocation() {
    if (lookup.state !== "found" || !lookup.municipality) return;
    setStateCode(lookup.stateCode);
    setMunicipality(lookup.municipality);
    setAutoNote("Estado e município atualizados pelo CEP. Confira antes de salvar.");
  }

  return (
    <form
      // Envio manual (e não action={...}): o React 19 reinicia o formulário depois de uma action e o
      // <select> controlado de Estado voltava a "Selecione" com o estado interno ainda preenchido.
      onSubmit={(event) => {
        event.preventDefault();
        const data = new FormData(event.currentTarget);
        startSave(() => formAction(data));
      }}
      noValidate
      className="space-y-4"
      aria-describedby={serverError && !serverError.field ? `${ids}-form-error` : undefined}
    >
      <input type="hidden" name="state_code" value={stateCode ?? ""} />
      <input type="hidden" name="municipality_code" value={municipality?.code ?? ""} />

      {serverError && !serverError.field && (
        <Alert variant="destructive" id={`${ids}-form-error`}>
          {SAVE_ERROR_MESSAGES[serverError.error]}
        </Alert>
      )}

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <Field
          label="CEP"
          htmlFor={`${ids}-postal`}
          error={postalMessage}
          hint={!postalMessage ? "Comece pelo CEP: ele preenche estado, município e bairro." : undefined}
        >
          <div className="relative">
            <Input
              id={`${ids}-postal`}
              name="postal_code"
              inputMode="numeric"
              autoComplete="postal-code"
              placeholder="00000-000"
              maxLength={9}
              value={postalCode}
              invalid={Boolean(postalMessage) || blockingPostal}
              aria-describedby={postalMessage ? `${ids}-postal-error` : `${ids}-postal-hint`}
              onChange={(event) => setPostalCode(formatPostalCode(event.target.value))}
              onBlur={() => setTouched((t) => ({ ...t, postalCode: true }))}
            />
            {lookup.state === "loading" && (
              <Loader2 className="absolute right-3 top-1/2 h-4 w-4 -translate-y-1/2 animate-spin text-muted-foreground" aria-hidden="true" />
            )}
          </div>
        </Field>

        <Field label="País" htmlFor={`${ids}-country`} hint="O MMKYU atende colecionadores no Brasil por enquanto.">
          <Select id={`${ids}-country`} value="BR" disabled aria-describedby={`${ids}-country-hint`}>
            <option value="BR">Brasil</option>
          </Select>
        </Field>

        <Field label="Estado" htmlFor={`${ids}-state`} error={fieldError("state")}>
          <Select
            id={`${ids}-state`}
            value={stateCode ?? ""}
            required
            invalid={Boolean(fieldError("state"))}
            onChange={(event) => {
              const next = event.target.value === "" ? null : Number(event.target.value);
              if (next !== stateCode) setMunicipality(null);
              setStateCode(next);
              setAutoNote(null);
            }}
          >
            <option value="">Selecione o estado</option>
            {FEDERATIVE_UNITS.map((uf) => (
              <option key={uf.code} value={uf.code}>
                {uf.name} ({uf.acronym})
              </option>
            ))}
          </Select>
        </Field>

        <div>
          <MunicipalityCombobox
            id={`${ids}-municipality`}
            stateCode={stateCode}
            value={municipality}
            error={fieldError("municipality") ?? null}
            onChange={(next) => {
              setMunicipality(next);
              setAutoNote(null);
            }}
          />
        </div>

        <Field
          label="Bairro"
          htmlFor={`${ids}-neighborhood`}
          error={neighborhoodMessage}
          hint={!neighborhoodMessage ? "Como você costuma chamar o seu bairro." : undefined}
        >
          <Input
            id={`${ids}-neighborhood`}
            name="neighborhood"
            autoComplete="address-level3"
            maxLength={NEIGHBORHOOD_MAX + 20}
            value={neighborhood}
            invalid={Boolean(neighborhoodMessage)}
            aria-describedby={neighborhoodMessage ? `${ids}-neighborhood-error` : `${ids}-neighborhood-hint`}
            onChange={(event) => {
              setNeighborhood(event.target.value);
              setAutoNote(null);
            }}
            onBlur={() => {
              setNeighborhood((v) => normalizeNeighborhood(v));
              setTouched((t) => ({ ...t, neighborhood: true }));
            }}
          />
          {lookup.state === "found" &&
            lookup.neighborhood &&
            normalizeNeighborhood(neighborhood) !== "" &&
            normalizeNeighborhood(neighborhood).toLocaleLowerCase("pt-BR") !== lookup.neighborhood.toLocaleLowerCase("pt-BR") &&
            postalCheck === "match" && (
              <button
                type="button"
                className="mt-1.5 text-xs text-primary-ink underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring rounded-sm"
                onClick={() => setNeighborhood(lookup.neighborhood ?? "")}
              >
                Usar o bairro do CEP: {lookup.neighborhood}
              </button>
            )}
        </Field>
      </div>

      <div aria-live="polite" className="space-y-2">
        {lookup.state === "loading" && <p className="text-xs text-muted-foreground">Consultando o CEP…</p>}
        {postalCheck === "not_found" && <InlineFeedback tone="error">CEP não encontrado. Confira os números.</InlineFeedback>}
        {(postalCheck === "state_mismatch" || postalCheck === "municipality_mismatch") && lookup.state === "found" && lookup.municipality && (
          <div className="flex flex-wrap items-center justify-between gap-2 rounded-md border border-warning/40 bg-warning/10 px-3 py-2 text-sm text-warning">
            <span>
              Este CEP é de {lookup.municipality.name} ({lookupUf?.acronym}). Confira o CEP ou use o município dele.
            </span>
            <Button type="button" variant="outline" size="sm" onClick={applyLookupLocation}>
              Usar {lookup.municipality.name} ({lookupUf?.acronym})
            </Button>
          </div>
        )}
        {postalCheck === "outside_reference" && (
          <InlineFeedback tone="warning">Não conseguimos confirmar o município deste CEP. Confira o estado e o município.</InlineFeedback>
        )}
        {lookup.state === "unavailable" && (
          <p className="text-xs text-muted-foreground">
            Não foi possível consultar o CEP agora. Você pode salvar mesmo assim.
          </p>
        )}
        {postalCheck === "match" && !autoNote && <p className="text-xs text-success">CEP confere com o município.</p>}
        {autoNote && <p className="text-xs text-muted-foreground">{autoNote}</p>}
      </div>

      <div className="flex flex-wrap items-center justify-end gap-2 border-t border-border pt-4">
        <Button type="button" variant="ghost" size="sm" onClick={onCancel} disabled={saving}>
          Cancelar
        </Button>
        <Button type="submit" size="sm" disabled={!canSave}>
          {saving ? "Salvando…" : "Salvar localização"}
        </Button>
      </div>
    </form>
  );
}

function Field({
  label,
  htmlFor,
  hint,
  error,
  children,
}: {
  label: string;
  htmlFor: string;
  hint?: string;
  error?: string | null;
  children: React.ReactNode;
}) {
  return (
    <div className="min-w-0 space-y-1.5">
      <Label htmlFor={htmlFor}>{label}</Label>
      {children}
      {error ? (
        <p id={`${htmlFor}-error`} className="text-xs text-destructive dark:text-destructive-foreground">
          {error}
        </p>
      ) : hint ? (
        <p id={`${htmlFor}-hint`} className="text-xs text-muted-foreground">
          {hint}
        </p>
      ) : null}
    </div>
  );
}

function MunicipalityCombobox({
  id,
  stateCode,
  value,
  error,
  onChange,
}: {
  id: string;
  stateCode: number | null;
  value: MunicipalityOption | null;
  error: string | null;
  onChange: (next: MunicipalityOption | null) => void;
}) {
  const listboxId = `${id}-listbox`;
  const [text, setText] = useState(value?.name ?? "");
  const [open, setOpen] = useState(false);
  const [items, setItems] = useState<MunicipalityOption[]>([]);
  const [status, setStatus] = useState<"idle" | "loading" | "error" | "unavailable">("idle");
  const [active, setActive] = useState(-1);
  const [touched, setTouched] = useState(false);
  const seq = useRef(0);

  // Mantém o texto alinhado à seleção externa (troca de estado, sugestão do CEP).
  useEffect(() => {
    setText(value?.name ?? "");
  }, [value?.code, value?.name]);

  useEffect(() => {
    if (!open || stateCode === null) return;
    const mySeq = ++seq.current;
    setStatus("loading");
    const timer = setTimeout(async () => {
      const result = await searchMunicipalitiesAction(stateCode, value && text === value.name ? "" : text);
      if (mySeq !== seq.current) return;
      if (result.ok) {
        setItems(result.items);
        setStatus("idle");
        setActive(result.items.length > 0 ? 0 : -1);
      } else {
        setItems([]);
        setStatus(result.error === "UNAVAILABLE" ? "unavailable" : "error");
      }
    }, 200);
    return () => clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [text, open, stateCode]);

  function choose(option: MunicipalityOption) {
    onChange(option);
    setText(option.name);
    setOpen(false);
    setTouched(true);
  }

  const disabled = stateCode === null;
  const missing = touched && !open && !disabled && value === null;
  const message = error ?? (missing ? "Escolha um município da lista." : null);
  const ufAcronym = stateCode !== null ? federativeUnitByCode(stateCode)?.acronym : null;

  return (
    <div className="min-w-0 space-y-1.5">
      <Label htmlFor={id}>Município</Label>
      <div className="relative">
        <Input
          id={id}
          role="combobox"
          aria-expanded={open}
          aria-controls={listboxId}
          aria-autocomplete="list"
          aria-activedescendant={open && active >= 0 ? `${listboxId}-${active}` : undefined}
          aria-describedby={message ? `${id}-error` : `${id}-hint`}
          autoComplete="off"
          disabled={disabled}
          placeholder={disabled ? "Escolha o estado primeiro" : "Digite para buscar"}
          value={text}
          invalid={Boolean(message)}
          onFocus={() => !disabled && setOpen(true)}
          onBlur={() => {
            setOpen(false);
            setTouched(true);
            if (value) setText(value.name);
          }}
          onChange={(event) => {
            setText(event.target.value);
            setOpen(true);
            if (value) onChange(null);
          }}
          onKeyDown={(event) => {
            if (event.key === "ArrowDown") {
              event.preventDefault();
              setOpen(true);
              setActive((a) => Math.min(a + 1, items.length - 1));
            } else if (event.key === "ArrowUp") {
              event.preventDefault();
              setActive((a) => Math.max(a - 1, 0));
            } else if (event.key === "Enter") {
              if (open && active >= 0 && items[active]) {
                event.preventDefault();
                choose(items[active]);
              }
            } else if (event.key === "Escape") {
              setOpen(false);
            }
          }}
        />
        {open && !disabled && (
          <ul
            id={listboxId}
            role="listbox"
            aria-label={`Municípios ${ufAcronym ? `de ${ufAcronym}` : ""}`}
            className="absolute z-50 mt-1 max-h-64 w-full overflow-y-auto rounded-lg border border-border bg-surface py-1 shadow-panel"
          >
            {status === "loading" && items.length === 0 ? (
              <li className="flex items-center gap-2 px-3 py-2 text-sm text-muted-foreground">
                <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" />
                Buscando…
              </li>
            ) : status === "error" ? (
              <li className="px-3 py-2 text-sm text-destructive dark:text-destructive-foreground">Não foi possível buscar agora. Tente novamente.</li>
            ) : status === "unavailable" ? (
              <li className="px-3 py-2 text-sm text-muted-foreground">A lista de municípios ainda não está disponível.</li>
            ) : items.length === 0 ? (
              <li className="px-3 py-2 text-sm text-muted-foreground">Nenhum município encontrado.</li>
            ) : (
              items.map((option, index) => (
                <li
                  key={option.code}
                  id={`${listboxId}-${index}`}
                  role="option"
                  aria-selected={index === active}
                  onMouseDown={(event) => {
                    event.preventDefault();
                    choose(option);
                  }}
                  onMouseEnter={() => setActive(index)}
                  className={cn(
                    "flex cursor-pointer items-center justify-between gap-2 px-3 py-2 text-sm",
                    index === active ? "bg-accent" : "hover:bg-surface-muted",
                  )}
                >
                  <span className="truncate">{option.name}</span>
                  {ufAcronym && <span className="shrink-0 text-xs text-muted-foreground">{ufAcronym}</span>}
                </li>
              ))
            )}
          </ul>
        )}
      </div>
      {message ? (
        <p id={`${id}-error`} className="text-xs text-destructive dark:text-destructive-foreground">
          {message}
        </p>
      ) : (
        <p id={`${id}-hint`} className="text-xs text-muted-foreground">
          Lista oficial do IBGE{ufAcronym ? ` para ${ufAcronym}` : ""}.
        </p>
      )}
    </div>
  );
}
