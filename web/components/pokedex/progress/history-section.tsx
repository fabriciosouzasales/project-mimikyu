import { AlertTriangle, CalendarDays, Flag, Info } from "lucide-react";
import {
  EVOLUTION_ANCHOR,
  type EvolutionModel,
  changeSummary,
  changeWhen,
  dayText,
  gapText,
  generationSlopes,
  milestonesCrossed,
  ofText,
  percentOf,
  readAtText,
  signedCount,
} from "@/lib/pokedex/evolution";
import { EvolutionChart } from "./evolution-chart";
import { HistoryOrigin } from "./history-origin";
import evo from "./evolution.module.css";
import styles from "./history.module.css";
import page from "./progress-page.module.css";

const N = new Intl.NumberFormat("pt-BR");

/**
 * P8-H nativa de "Meu progresso" (P8-UX, quarta rodada): a jornada no tempo.
 *
 * - Nenhum ou um fechamento: a origem (`HistoryOrigin`) — o marco do primeiro fechamento e o agora,
 *   com a variação observada; nenhuma série, nenhum dia futuro desenhado.
 * - Mais de um dia: a série real (degraus, lacunas interrompidas, objetivo em painel próprio, agora
 *   separado do último registro), os marcos cruzados entre registros, a comparação por geração
 *   (primeiro registro → agora) e as mudanças registradas sob demanda.
 * Só leitura da 5401 + estado atual canônico; nenhuma regra nova.
 */
export function HistorySection({ evolution, nowDay }: { evolution: EvolutionModel | "failed"; nowDay: string }) {
  return (
    <section id={EVOLUTION_ANCHOR} className={styles.history} aria-labelledby="progresso-historia">
      <div className={styles.head}>
        <h2 id="progresso-historia" className={styles.title}>
          <CalendarDays className={styles.titleIcon} aria-hidden="true" />
          Sua jornada no tempo
        </h2>
        {evolution !== "failed" && evolution.trackingSince ? (
          <p className={styles.headNote}>
            Registrada automaticamente uma vez por dia desde {dayText(evolution.trackingSince)}
            {evolution.lastCoveredDay && evolution.lastCoveredDay !== evolution.trackingSince ? `; último registro em ${dayText(evolution.lastCoveredDay)}` : ""}.
          </p>
        ) : null}
      </div>

      {evolution === "failed" ? (
        <p className={page.note} role="status">
          <AlertTriangle className="h-4 w-4" aria-hidden="true" />
          <span>Não conseguimos carregar sua jornada agora. Seu progresso não mudou.</span>
        </p>
      ) : evolution.state === "none" || (evolution.state === "single" && evolution.coveredDays <= 1) ? (
        <HistoryOrigin model={evolution} nowDay={nowDay} />
      ) : (
        <Series model={evolution} nowDay={nowDay} />
      )}
    </section>
  );
}

/** Mesmo critério do gráfico (> 180 dias): ganha a janela ajustável e um pouco mais de altura. */
function longSpan(since: string, nowDay: string): boolean {
  return (Date.parse(`${nowDay}T00:00:00Z`) - Date.parse(`${since}T00:00:00Z`)) / 86_400_000 > 178;
}

function Series({ model, nowDay }: { model: EvolutionModel; nowDay: string }) {
  const milestones = milestonesCrossed(model.snapshots);
  const slopes = generationSlopes(model);
  const changes = model.changes.filter((c) => c.kind === "change");
  const sinceStart = model.sinceStart!;
  return (
    <div className={styles.series}>
      <p className={styles.lead}>
        Desde {dayText(model.trackingSince!)}:{" "}
        <strong>
          {signedCount(sinceStart.conquered)} {Math.abs(sinceStart.conquered) === 1 ? "espécie conquistada" : "espécies conquistadas"}
        </strong>
        {sinceStart.objectiveChanged && sinceStart.kept !== null ? ` (nas gerações mantidas: ${signedCount(sinceStart.kept)}; o objetivo mudou no período)` : ""}.
      </p>

      <div className={styles.chartWrap}>
        <ul className={evo.legend} aria-hidden="true">
          <li>
            <span className={evo.swatchLine} /> Conquistadas (registros diários)
          </li>
          <li>
            <span className={evo.swatchDash} /> Objetivo
          </li>
          <li>
            <span className={evo.swatchDiamond} /> Objetivo, regra ou situação mudou
          </li>
          <li>
            <span className={evo.swatchNow} /> Agora (atual)
          </li>
          {model.gaps.length ? (
            <li>
              <span className={evo.swatchGap} /> Sem registro
            </li>
          ) : null}
        </ul>
        <EvolutionChart model={model} nowDay={nowDay} height={longSpan(model.trackingSince!, nowDay) ? 330 : 280} />
      </div>

      {milestones.length || model.gaps.length || model.ruleBreaks.length ? (
        <ul className={styles.annotations}>
          {milestones.map((m) => (
            <li key={`m-${m.percent}-${m.day}`} className={styles.annotation}>
              <Flag className="h-3.5 w-3.5" aria-hidden="true" />
              {m.percent === 100 ? "Objetivo completo" : `${m.percent}%`} registrado em {dayText(m.day)}
              {m.acrossGap ? " (depois de um período sem registro)" : ""}
            </li>
          ))}
          {model.gaps.map((g) => (
            <li key={`g-${g.from}`} className={styles.annotation} data-kind="gap">
              {gapText(g)}
            </li>
          ))}
          {model.ruleBreaks.map((d) => (
            <li key={`r-${d}`} className={styles.annotation}>
              <Info className="h-3.5 w-3.5" aria-hidden="true" />
              Regra de cálculo atualizada em {dayText(d)}: comparações que atravessam essa data podem refletir o método.
            </li>
          ))}
        </ul>
      ) : null}

      {slopes.length ? (
        <div className={styles.slopes}>
          <h3 className={styles.subTitle}>Por geração, do primeiro registro até agora</h3>
          <ul className={styles.slopeList}>
            {slopes.map((s) => {
              const lo = Math.min(s.from, s.to);
              const hi = Math.max(s.from, s.to);
              return (
                <li key={s.code} className={styles.slope} data-status={s.status}>
                  <span className={styles.slopeName}>{s.label}</span>
                  <span
                    className={styles.slopeTrack}
                    role="img"
                    aria-label={`${s.label}: de ${Math.floor(s.from)}% para ${Math.floor(s.to)}%${s.status === "kept" ? ` (${signedCount(s.delta)})` : s.status === "added" ? ", incluída no objetivo" : ", removida do objetivo"}`}
                  >
                    <span className={styles.slopeSpan} style={{ left: `${lo}%`, width: `${hi - lo}%` }} />
                    <span className={styles.slopeFrom} style={{ left: `${s.from}%` }} />
                    <span className={styles.slopeTo} style={{ left: `${s.to}%` }} />
                  </span>
                  <span className={styles.slopeDelta}>
                    {s.status === "kept" ? (s.delta === 0 ? "—" : signedCount(s.delta)) : s.status === "added" ? "incluída" : "removida"}
                  </span>
                </li>
              );
            })}
          </ul>
        </div>
      ) : null}

      {changes.length ? (
        <details className={styles.more}>
          <summary className={page.link}>Mudanças registradas ({N.format(changes.length)})</summary>
          <ol className={evo.changes}>
            {model.changes.map((c) => (
              <li key={c.day} className={evo.change}>
                <div className={evo.changeWhen}>
                  {changeWhen(c)}
                  <span>
                    {ofText(c.conquered.after, c.total.after)}, {readAtText(c.capturedAt)}
                  </span>
                </div>
                <ul className={evo.changeLines}>
                  {changeSummary(c).map((line) => (
                    <li key={line}>{line}</li>
                  ))}
                </ul>
              </li>
            ))}
          </ol>
        </details>
      ) : null}
    </div>
  );
}
