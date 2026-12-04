"use client";

import { type ReactNode, useId, useState } from "react";
import styles from "./dashboard.module.css";

/** Opção do seletor: texto, ou ícone com rótulo acessível (o nome vai para `aria-label` e `title`). */
export type ViewOption = string | { label: string; icon: ReactNode };

/**
 * DASH-V1-04C — alternância de visualização dentro de um bloco (ex.: "Colunas | Barras"). Só a
 * visualização ativa é montada (gráfico alternativo não inicializa até ser pedido). Os conteúdos
 * vêm prontos do servidor; aqui só se escolhe qual mostrar. Botões com `aria-pressed` (teclado:
 * Tab + Enter/Espaço); a região mostrada é anunciada pelo rótulo do grupo.
 *
 * DASH-V1-04D — `leading`: controles do bloco (ex.: ordenação) na mesma linha do seletor, que então
 * fica alinhado à direita dessa linha em vez de ir para o canto do cartão.
 */
export function ViewSwitch({
  label,
  options,
  leading,
  children,
}: {
  label: string;
  options: readonly ViewOption[];
  leading?: ReactNode;
  children: ReactNode[];
}) {
  const [active, setActive] = useState(0);
  const regionId = useId();
  const group = (
    <div className={`${styles.viewSwitch} ${leading ? styles.viewSwitchInline : ""}`} role="group" aria-label={label}>
      {options.map((option, index) => {
        const name = typeof option === "string" ? option : option.label;
        return (
          <button
            key={name}
            type="button"
            className={`${styles.viewSwitchItem} ${typeof option === "string" ? "" : styles.viewSwitchIcon}`}
            aria-pressed={index === active}
            aria-controls={regionId}
            aria-label={typeof option === "string" ? undefined : name}
            title={typeof option === "string" ? undefined : name}
            onClick={() => setActive(index)}
          >
            {typeof option === "string" ? option : option.icon}
          </button>
        );
      })}
    </div>
  );
  return (
    <>
      {leading ? (
        <div className={styles.viewToolbar}>
          {leading}
          {group}
        </div>
      ) : (
        group
      )}
      <div id={regionId} className={styles.viewSwitchRegion}>
        {children[active]}
      </div>
    </>
  );
}
