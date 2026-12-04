import { dayIndex } from "../reports/completion-history.ts";
import { type EvolutionModel, dayText, ofText, shortDayText } from "./evolution.ts";

/**
 * Pokédex P8-H — `option` do gráfico de evolução (ECharts, via `MMKYUChart`), PURA e testável.
 *
 * - Conquistadas: linha em DEGRAUS (o valor do fechamento vale até o fechamento seguinte), um trecho
 *   por intervalo comprovado; entre trechos um valor vazio interrompe a linha — lacuna nunca ligada.
 *   No gráfico completo ("Sua jornada no tempo", ajuste visual da homologação P8-H/N2) a mesma série
 *   é desenhada como CURVA SUAVE entre os fechamentos: `smoothMonotone: "x"` deixa a tangente
 *   horizontal em cada fechamento, então cada trecho fica entre os dois valores medidos — a curva
 *   passa exatamente pelos pontos, sem pico nem queda artificial. O gráfico compacto segue em degraus.
 * - Objetivo: painel PRÓPRIO abaixo (mesmo eixo do tempo), degraus tracejados — grandeza separada.
 * - Fechamentos com mudança: pontos; mudança de objetivo, de regra ou de situação: losango.
 * - Agora (informação atual, não fechamento): ponto vazado SEPARADO, nunca ligado ao último fechamento.
 * - Períodos sem registro: faixa neutra listada também em texto (não depende de cor).
 * Cores vêm dos tokens do tema (claro/escuro) lidos pelo componente.
 */

export type EvolutionChartTokens = {
  textColor: string;
  mutedColor: string;
  borderColor: string;
  surfaceColor: string;
  primaryColor: string;
  primaryInkColor: string;
};

const DAY_MS = 86_400_000;
/** Suavização leve da série "Conquistadas" no gráfico completo (0 = reta, 1 = máxima). */
export const CONQUERED_SMOOTH = 0.35;
/**
 * Linhas horizontais de grade do gráfico completo: mesma cor do token `--border` do tema (claro e
 * escuro), com ~70% menos intensidade que o padrão do `MMKYUChart` (opacidade 0,5 → 0,15). Só a grade;
 * séries, rótulos e eixos continuam como estão.
 */
export const GRID_LINE_OPACITY = 0.15;
export function dayX(day: string): number {
  return dayIndex(day) * DAY_MS + DAY_MS / 2;
}

/** Escala "redonda" de até 5 divisões entre o menor e o maior valor (eixo não começa em zero, mas é rotulado). */
export function niceRange(min: number, max: number): { min: number; max: number; interval: number } {
  const lo = Math.max(0, min);
  const span = Math.max(4, max - lo);
  const raw = span / 4;
  const pow = 10 ** Math.floor(Math.log10(raw));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * pow).find((s) => s >= raw) ?? 10 * pow;
  const nmin = Math.max(0, Math.floor(lo / step) * step - (lo === max ? step : 0));
  let nmax = Math.ceil(max / step) * step;
  if (nmax === max) nmax += step;
  return { min: nmin, max: nmax, interval: step };
}

type Pair = [number, number | null];

export function evolutionChartData(model: EvolutionModel, nowDay: string) {
  const conquered: Pair[] = [];
  const objective: Pair[] = [];
  model.segments.forEach((seg, i) => {
    if (i > 0) {
      conquered.push([dayX(seg.from) - DAY_MS / 2, null]);
      objective.push([dayX(seg.from) - DAY_MS / 2, null]);
    }
    for (const p of seg.points) {
      conquered.push([dayX(p.day), p.conquered]);
      objective.push([dayX(p.day), p.total]);
    }
  });
  const marked = new Set(model.changes.filter((c) => c.objective || c.ruleChanged || c.lifecycle).map((c) => c.day));
  const closings = model.changes.map((c) => ({
    value: [dayX(c.day), c.conquered.after] as [number, number],
    symbol: marked.has(c.day) ? "diamond" : "circle",
    symbolSize: marked.has(c.day) ? 11 : 7,
    tip: `${c.kind === "start" ? "Início" : "Fechamento"} de ${dayText(c.day)}: ${ofText(c.conquered.after, c.total.after)}`,
  }));
  const values = [...conquered.map((p) => p[1]).filter((v): v is number => v !== null), model.now.conquered];
  const totals = [...objective.map((p) => p[1]).filter((v): v is number => v !== null), model.now.total];
  const xMin = dayX(model.trackingSince ?? nowDay) - DAY_MS;
  const xMax = dayX(nowDay) + DAY_MS;
  return {
    conquered,
    objective,
    closings,
    now: { value: [dayX(nowDay), model.now.conquered] as [number, number], tip: `Agora (atual, ainda não é fechamento): ${ofText(model.now.conquered, model.now.total)}` },
    nowObjective: [dayX(nowDay), model.now.total] as [number, number],
    gaps: model.gaps.map((g) => [dayX(g.from) - DAY_MS / 2, dayX(g.to) + DAY_MS / 2] as [number, number]),
    yConquered: niceRange(Math.min(...values), Math.max(...values)),
    yObjective: niceRange(Math.min(...totals), Math.max(...totals)),
    xMin,
    xMax,
    spanDays: Math.round((xMax - xMin) / DAY_MS),
  };
}

function axisLabel(spanDays: number) {
  const MONTHS = ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"];
  return (ms: number) => {
    const d = new Date(ms);
    if (spanDays > 730) return String(d.getUTCFullYear());
    return spanDays > 75 ? `${MONTHS[d.getUTCMonth()]}/${String(d.getUTCFullYear()).slice(2)}` : `${String(d.getUTCDate()).padStart(2, "0")}/${String(d.getUTCMonth() + 1).padStart(2, "0")}`;
  };
}

export function evolutionChartOption(model: EvolutionModel, opts: { nowDay: string; tokens: EvolutionChartTokens; compact?: boolean; animate?: boolean }) {
  const { tokens, compact = false } = opts;
  const d = evolutionChartData(model, opts.nowDay);
  const fmt = new Intl.NumberFormat("pt-BR");
  const gapArea = d.gaps.length
    ? {
        silent: true,
        itemStyle: { color: tokens.borderColor, opacity: 0.35 },
        data: d.gaps.map(([a, b]) => [{ xAxis: a }, { xAxis: b }]),
      }
    : undefined;

  if (compact) {
    return {
      animation: Boolean(opts.animate),
      grid: { left: 4, right: 10, top: 8, bottom: 6 },
      xAxis: { type: "time", min: d.xMin, max: d.xMax, show: false },
      yAxis: { type: "value", min: d.yConquered.min, max: d.yConquered.max, show: false },
      tooltip: { show: false },
      series: [
        { type: "line", step: "end", data: d.conquered, showSymbol: false, connectNulls: false, lineStyle: { width: 2, color: tokens.primaryInkColor }, markArea: gapArea },
        { type: "scatter", data: [d.now.value], symbol: "emptyCircle", symbolSize: 8, itemStyle: { color: tokens.surfaceColor, borderColor: tokens.primaryColor, borderWidth: 2 } },
      ],
    };
  }

  const label = axisLabel(d.spanDays);
  // Histórico longo (P8-UX 8): janela ajustável sobre os MESMOS fechamentos — sem agregação, sem
  // reamostragem (`filterMode: "none"`); os pontos de fechamento comuns somem quando ficam densos
  // (a linha em degraus continua exata), os marcados (objetivo/regra/situação) ficam sempre.
  const zoom = d.spanDays > 180;
  const dense = d.closings.length > 60;
  const closings = dense ? d.closings.filter((c) => c.symbol === "diamond") : d.closings;
  return {
    animation: Boolean(opts.animate),
    grid: [
      { left: 52, right: 18, top: 16, height: zoom ? "50%" : "56%" },
      { left: 52, right: 18, top: zoom ? "68%" : "76%", bottom: zoom ? 64 : 28 },
    ],
    dataZoom: zoom
      ? [
          { type: "inside", xAxisIndex: [0, 1], filterMode: "none", zoomOnMouseWheel: "shift" },
          {
            type: "slider",
            xAxisIndex: [0, 1],
            filterMode: "none",
            height: 18,
            bottom: 8,
            showDetail: false,
            brushSelect: false,
            borderColor: tokens.borderColor,
            fillerColor: "rgba(128,128,128,0.08)",
            dataBackground: { lineStyle: { color: tokens.mutedColor, opacity: 0.5 }, areaStyle: { opacity: 0 } },
            selectedDataBackground: { lineStyle: { color: tokens.primaryInkColor }, areaStyle: { opacity: 0 } },
            handleStyle: { color: tokens.surfaceColor, borderColor: tokens.primaryColor },
            moveHandleStyle: { color: tokens.primaryColor, opacity: 0.6 },
            emphasis: { handleStyle: { borderColor: tokens.primaryInkColor }, moveHandleStyle: { color: tokens.primaryInkColor } },
          },
        ]
      : undefined,
    xAxis: [
      { type: "time", gridIndex: 0, min: d.xMin, max: d.xMax, axisLabel: { show: false }, axisTick: { show: false }, splitLine: { show: false } },
      { type: "time", gridIndex: 1, min: d.xMin, max: d.xMax, axisLabel: { formatter: label, hideOverlap: true }, splitLine: { show: false } },
    ],
    yAxis: [
      { type: "value", gridIndex: 0, min: d.yConquered.min, max: d.yConquered.max, interval: d.yConquered.interval, name: "Conquistadas", nameTextStyle: { align: "left", color: tokens.mutedColor }, axisLabel: { formatter: (v: number) => fmt.format(v) }, splitLine: { lineStyle: { color: tokens.borderColor, opacity: GRID_LINE_OPACITY } } },
      { type: "value", gridIndex: 1, min: d.yObjective.min, max: d.yObjective.max, splitNumber: 1, name: "Objetivo", nameTextStyle: { align: "left", color: tokens.mutedColor }, axisLabel: { formatter: (v: number) => fmt.format(v) }, splitLine: { lineStyle: { color: tokens.borderColor, opacity: GRID_LINE_OPACITY } } },
    ],
    tooltip: {
      trigger: "item",
      formatter: (p: { data?: { tip?: string } }) => p.data?.tip ?? "",
    },
    series: [
      {
        name: "Conquistadas",
        type: "line",
        smooth: CONQUERED_SMOOTH,
        smoothMonotone: "x",
        xAxisIndex: 0,
        yAxisIndex: 0,
        data: d.conquered,
        showSymbol: false,
        connectNulls: false,
        lineStyle: { width: 2.5, color: tokens.primaryInkColor },
        markArea: gapArea,
        silent: true,
      },
      {
        name: "Fechamentos",
        type: "scatter",
        xAxisIndex: 0,
        yAxisIndex: 0,
        data: closings.map((c) => ({ value: c.value, symbol: c.symbol, symbolSize: c.symbolSize, tip: c.tip })),
        itemStyle: { color: tokens.primaryInkColor, borderColor: tokens.surfaceColor, borderWidth: 1.5 },
      },
      {
        name: "Agora",
        type: "scatter",
        xAxisIndex: 0,
        yAxisIndex: 0,
        data: [{ value: d.now.value, tip: d.now.tip }],
        symbol: "circle",
        symbolSize: 13,
        itemStyle: { color: tokens.surfaceColor, borderColor: tokens.primaryInkColor, borderWidth: 3 },
        label: { show: true, position: "top", formatter: "agora", color: tokens.mutedColor, fontSize: 11 },
      },
      {
        name: "Objetivo",
        type: "line",
        step: "end",
        xAxisIndex: 1,
        yAxisIndex: 1,
        data: d.objective,
        showSymbol: false,
        connectNulls: false,
        lineStyle: { width: 1.5, type: "dashed", color: tokens.mutedColor },
        markArea: gapArea,
        silent: true,
      },
      {
        name: "Objetivo agora",
        type: "scatter",
        xAxisIndex: 1,
        yAxisIndex: 1,
        data: [{ value: d.nowObjective, tip: `Objetivo agora: ${fmt.format(model.now.total)} espécies` }],
        symbol: "emptyCircle",
        symbolSize: 8,
        itemStyle: { color: tokens.surfaceColor, borderColor: tokens.mutedColor, borderWidth: 2 },
      },
    ],
  };
}

/** Descrição textual do gráfico (leitor de tela). */
export function evolutionChartAria(model: EvolutionModel): string {
  if (!model.first) return "Ainda não há fechamentos registrados.";
  const parts = [
    `Evolução das espécies conquistadas desde ${dayText(model.first.day)}: de ${ofText(model.first.conquered, model.first.total)} no primeiro fechamento`,
    model.last && model.last !== model.first ? `para ${ofText(model.last.conquered, model.last.total)} no fechamento de ${shortDayText(model.last.day)}` : "",
    `; agora, ${ofText(model.now.conquered, model.now.total)}.`,
  ];
  if (model.gaps.length) parts.push(` ${model.gaps.length === 1 ? "Há 1 período" : `Há ${model.gaps.length} períodos`} sem registro.`);
  return parts.join(" ").replace(/\s+;/, ";");
}
