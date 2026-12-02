import { Award, BookOpen, Check, Compass, Crown, Layers, type LucideIcon, Medal, Search, Shield, Sprout, Star } from "lucide-react";
import type { TrainerJourney as Journey } from "@/lib/pokedex/trainer-levels";
import styles from "./trainer-journey.module.css";

const N = new Intl.NumberFormat("pt-BR");

function species(n: number): string {
  return `${N.format(n)} ${n === 1 ? "espécie" : "espécies"}`;
}

/** Emblema de cada nível (ícones do lucide já usado no produto; nada novo instalado). */
const EMBLEM: readonly LucideIcon[] = [Sprout, BookOpen, Compass, Search, Layers, Award, Star, Medal, Shield, Crown];

/**
 * Forma do selo por patamar — a jornada ganha acabamento à medida que avança:
 * 1–3 círculo · 4–6 quadrado arredondado · 7–8 hexágono · 9 Elite escudo · 10 Lendário losango.
 */
function tier(level: number): "circle" | "square" | "hex" | "shield" | "diamond" {
  if (level <= 3) return "circle";
  if (level <= 6) return "square";
  if (level <= 8) return "hex";
  return level === 9 ? "shield" : "diamond";
}

/**
 * Pokédex P8-UX — Jornada do Treinador (oitava rodada). Uma faixa contínua, sem bloco dentro de
 * bloco: à esquerda, o nível atual e o alvo; à direita, a régua dos dez selos. Cada nível tem seu
 * emblema e sua forma (a forma evolui por patamar; Elite e Lendário com acabamento próprio).
 *
 * Estados, sem depender só de cor: vencido = selo cheio dourado + carimbo ✓ + trilho dourado;
 * atual = maior, com brilho e "Você está aqui"; próximo = contorno dourado e "faltam X";
 * futuro = contorno fino e emblema apagado. Só leitura; nada gravado.
 */
export function TrainerJourney({ journey, objectiveTotal }: { journey: Journey; objectiveTotal: number }) {
  const { current, next, levels, national, legendary, conquered } = journey;
  const won = current.level - 1;
  const beyondObjective = next !== null && next.at > objectiveTotal;
  const span = next ? next.at - current.at : 0;
  const into = conquered - current.at;

  return (
    <section className={styles.journey} aria-labelledby="progresso-jornada" data-legendary={legendary || undefined}>
      <div className={styles.now}>
        <h2 id="progresso-jornada" className={styles.title}>
          Jornada do Treinador
        </h2>
        <p className={styles.levelName}>{current.name}</p>
        <p className={styles.levelMeta}>
          Nível {current.level} de {levels.length}
          <span className={styles.srOnly}>{won > 0 ? `, ${won === 1 ? "1 nível conquistado" : `${won} níveis conquistados`}` : ""}</span>
        </p>
        {next ? (
          <div className={styles.target}>
            <div className={styles.bar} aria-hidden="true">
              <span style={{ width: `${journey.withinPercent}%` }} />
            </div>
            <p className={styles.targetText}>
              Faltam <strong>{N.format(next.remaining)}</strong> para <strong>{next.name}</strong>
              <span className={styles.srOnly}>
                : {species(next.remaining)} ({N.format(into)} de {N.format(span)} deste nível)
              </span>
              {beyondObjective ? <span className={styles.targetOf}>, além do seu objetivo atual</span> : null}
            </p>
          </div>
        ) : (
          <p className={styles.targetText}>
            <strong>Jornada completa:</strong> as {species(national)} da Pokédex Nacional.
          </p>
        )}
      </div>

      <ol className={styles.seals} style={{ "--within": `${journey.withinPercent}%` } as React.CSSProperties}>
        {levels.map((lv) => {
          const state = lv.level < current.level ? "done" : lv.level === current.level ? "current" : lv.level === current.level + 1 ? "next" : "future";
          const final = lv.level === levels.length;
          const Icon = EMBLEM[lv.level - 1]!;
          const caption =
            state === "current"
              ? "Você está aqui"
              : state === "next" && next
                ? `faltam ${N.format(next.remaining)}`
                : final
                  ? `todas as ${N.format(lv.at)}`
                  : lv.at === 0
                    ? "o começo"
                    : null;
          const sr = state === "done" ? "conquistado" : state === "current" ? "nível atual" : state === "next" ? "próximo nível" : "ainda por vir";
          return (
            <li
              key={lv.level}
              className={styles.seal}
              data-state={state}
              data-tier={tier(lv.level)}
              data-final={final || undefined}
              aria-current={state === "current" ? "step" : undefined}
            >
              <span className={styles.medal} aria-hidden="true">
                <span className={styles.shape}>
                  <Icon className={styles.icon} strokeWidth={2.25} />
                </span>
                {state === "done" ? (
                  <span className={styles.stamp}>
                    <Check strokeWidth={3.5} />
                  </span>
                ) : null}
              </span>
              {/* O nome do nível atual já é o título grande à esquerda; no selo, só "Você está aqui". */}
              <span className={state === "current" ? styles.srOnly : styles.sealName}>
                <span className={styles.srOnly}>Nível {lv.level}, </span>
                {lv.name}
              </span>
              <span className={styles.sealAt}>
                {caption ?? (
                  <>
                    {N.format(lv.at)}
                    <span className={styles.unit}> espécies</span>
                  </>
                )}
              </span>
              <span className={styles.srOnly}>, {sr}</span>
            </li>
          );
        })}
      </ol>
    </section>
  );
}
