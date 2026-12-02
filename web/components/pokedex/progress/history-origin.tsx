import { type EvolutionModel, dayText, ofText, percentOf, shortDayText, signedCount } from "@/lib/pokedex/evolution";
import styles from "./history.module.css";

const N = new Intl.NumberFormat("pt-BR");

/**
 * P8-UX — início da jornada no tempo (nenhum ou um fechamento): a ORIGEM.
 *
 * O marco do primeiro fechamento fica numa linha de referência (tracejada e neutra: é um nível, não
 * uma série); o agora — anel vazado, ainda não registrado — fica acima ou abaixo dela, com a
 * variação observada entre os dois numa chave. Nada liga o agora ao marco como se fosse um segundo
 * registro, e nenhum dia futuro é desenhado. A curva ocupa este lugar a partir do segundo fechamento.
 */
export function HistoryOrigin({ model, nowDay }: { model: EvolutionModel; nowDay: string }) {
  const { first, now } = model;
  const delta = first ? now.conquered - first.conquered : 0;
  const direction = !first || delta === 0 ? "flat" : delta > 0 ? "up" : "down";
  const objectiveChanged = first !== null && first.total !== now.total;
  const label = first
    ? `Primeiro fechamento em ${dayText(first.day)}: ${ofText(first.conquered, first.total)}. Agora, ainda não registrado: ${ofText(now.conquered, now.total)}; ${
        delta === 0 ? "sem variação" : `variação observada de ${signedCount(delta)}`
      }.`
    : `Ainda sem fechamento. Agora: ${ofText(now.conquered, now.total)}.`;

  return (
    <div className={styles.origin}>
      <div className={styles.plot} data-direction={direction} data-first={first ? "yes" : "no"} role="img" aria-label={label}>
        <span className={styles.reference} aria-hidden="true">
          <span className={styles.referenceLabel}>nível do primeiro fechamento</span>
        </span>
        {first ? (
          <span className={styles.mark} data-kind="first" aria-hidden="true">
            <span className={styles.markDot} />
            <span className={styles.markValue}>
              {N.format(first.conquered)}
              <small>{percentOf(first.conquered, first.total)}</small>
            </span>
          </span>
        ) : null}
        {first && delta !== 0 ? (
          <span className={styles.delta} aria-hidden="true">
            <span className={styles.deltaValue}>{signedCount(delta)}</span>
          </span>
        ) : null}
        <span className={styles.mark} data-kind="now" aria-hidden="true">
          <span className={styles.markValue}>
            {N.format(now.conquered)}
            <small>{percentOf(now.conquered, now.total)}</small>
          </span>
          <span className={styles.markDot} />
        </span>
        <span className={styles.axis} aria-hidden="true">
          <span className={styles.axisTick} data-kind="first">
            <strong>{first ? dayText(first.day) : "Virada do dia"}</strong>
            primeiro fechamento
          </span>
          <span className={styles.axisTick} data-kind="now">
            <strong>Agora, {shortDayText(nowDay)}</strong>
            ainda não registrado
          </span>
        </span>
      </div>

      <div className={styles.originText}>
        <p className={styles.originLead}>
          {!first ? (
            "O primeiro fechamento acontece automaticamente na virada do dia."
          ) : delta === 0 ? (
            "Nenhuma variação desde o primeiro fechamento."
          ) : (
            <>
              <strong>{signedCount(delta)}</strong> {Math.abs(delta) === 1 ? "espécie" : "espécies"} de variação observada desde o primeiro fechamento.
            </>
          )}
        </p>
        <p className={styles.caption}>
          {first ? "O agora ainda não é um registro: entra no histórico no próximo fechamento. " : ""}A curva da sua evolução começa no segundo fechamento.
          {objectiveChanged ? ` O objetivo mudou de ${N.format(first.total)} para ${N.format(now.total)} espécies no período.` : ""}
        </p>
      </div>
    </div>
  );
}
