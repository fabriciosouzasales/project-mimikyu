"use client";

import { useEffect, useMemo, useState } from "react";
import * as echarts from "echarts/core";
import { LineChart, ScatterChart } from "echarts/charts";
import { GridComponent, MarkAreaComponent, TooltipComponent } from "echarts/components";
import { LabelLayout } from "echarts/features";
import type { EChartsCoreOption } from "echarts/core";
import { MMKYUChart, useChartTokens } from "@/components/charts/mmkyu-chart";
import { withAlpha } from "@/lib/charts/hsl-token";
import type { EvolutionModel } from "@/lib/dashboard/collections-panel";

// ADR-033: cada consumidor registra só o que a própria `option` usa.
echarts.use([LineChart, ScatterChart, GridComponent, TooltipComponent, MarkAreaComponent, LabelLayout]);

const N = new Intl.NumberFormat("pt-BR");

function shortDay(day: string): string {
  const [, m, d] = day.split("-");
  return `${d}/${m}`;
}

function escapeHtml(text: string): string {
  return text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);
}

function signed(n: number): string {
  return `${n > 0 ? "+" : ""}${N.format(n)}`;
}

function usePrefersReducedMotion(): boolean {
  const [reduced, setReduced] = useState(true);
  useEffect(() => {
    const media = window.matchMedia("(prefers-reduced-motion: reduce)");
    const update = () => setReduced(media.matches);
    update();
    media.addEventListener("change", update);
    return () => media.removeEventListener("change", update);
  }, []);
  return reduced;
}

/**
 * DASH-V1-04 — "Evolução das Conquistas" (antes "Evolução da completude"): posições conquistadas desde o início do acompanhamento,
 * somando os objetivos (Set/Master Set), sobre o `MMKYUChart` (SVG, tema claro/escuro).
 *  - Degraus (`step: "end"`): o valor de um fechamento vale até o próximo.
 *  - Trechos separados por `"-"`: lacuna nunca é ligada.
 *  - Ponto "agora" à parte (completude lida agora, não fechamento).
 * Uma série só, em dourado, com área suave: a pergunta é "estou avançando?" — o detalhe por coleção
 * fica na lista de mudanças ao lado (texto, não só cor).
 */
export function CollectionsEvolutionChart({ model, nowDay, height }: { model: EvolutionModel; nowDay: string; height: number }) {
  const reduced = usePrefersReducedMotion();
  const tokens = useChartTokens();

  const option = useMemo<EChartsCoreOption>(() => {
    const data: (string | number)[][] = [];
    model.gains.forEach((segment, i) => {
      if (i > 0) data.push([segment[0]!.day, "-"]);
      for (const p of segment) data.push([p.day, p.gained]);
    });
    const since = model.trackingSince ? shortDay(model.trackingSince) : "o início";
    // Valor acumulado no dia de um acontecimento (para ancorar o marcador na linha).
    const gainedAt = new Map(model.gains.flat().map((p) => [p.day, p.gained]));
    const advances = model.events.filter((e) => e.gained !== 0 && gainedAt.has(e.day));
    const objectives = model.events.filter((e) => e.objectiveOnly && gainedAt.has(e.day));
    // Períodos sem registro entre trechos: faixa hachurada discreta (nunca uma linha ligando).
    const gaps = model.gains.slice(1).map((segment, i) => {
      const prev = model.gains[i]!;
      return [{ xAxis: prev[prev.length - 1]!.day }, { xAxis: segment[0]!.day }];
    });
    const eventTooltip = (day: string) => {
      const e = model.events.find((x) => x.day === day);
      if (!e) return "";
      const lines = e.items.map((it) =>
        it.diff !== 0
          ? `${escapeHtml(it.label)} · ${escapeHtml(it.name)}: ${signed(it.diff)}`
          : `${escapeHtml(it.label)} · ${escapeHtml(it.name)}: objetivo ${N.format(it.prevTotal)} → ${N.format(it.total)} posições`,
      );
      const when = e.afterGap ? `retomada em ${shortDay(day)} (diferença do período sem registro)` : `fechamento de ${shortDay(day)}`;
      return `<strong>${e.gained !== 0 ? `${signed(e.gained)} posições` : "Alteração de objetivo"}</strong><br/>${lines.join("<br/>")}<br/><span style="opacity:.7">${when}</span>`;
    };
    // DASH-V1-04D — proposta visual nova: área em degraus ancorada na base, cada conquista anotada
    // com o próprio ganho ("+6") em vez de uma legenda de símbolos, datas das pontas no eixo e o
    // trecho desde o último fechamento até "agora" tracejado (ainda não fechado — nunca ligado
    // como se fosse fechamento).
    const lastSegment = model.gains[model.gains.length - 1];
    const lastPoint = lastSegment?.[lastSegment.length - 1];
    const pending = lastPoint && model.gainedNow !== null && lastPoint.day < nowDay ? [[lastPoint.day, lastPoint.gained], [nowDay, model.gainedNow]] : [];
    const start = model.gains[0]?.[0]?.day;
    const maxY = Math.max(1, model.gainedNow ?? 0, ...model.gains.flat().map((p) => p.gained));
    return {
      // Só a entrada anima (troca de tema/tokens sem transição — ver DASH-V1-04B).
      animation: !reduced,
      animationDuration: 600,
      animationDurationUpdate: 0,
      grid: { left: 2, right: 10, top: 22, bottom: 20 },
      tooltip: {
        trigger: "item",
        backgroundColor: tokens.surfaceColor,
        borderColor: tokens.borderColor,
        textStyle: { color: tokens.textColor, fontSize: 12 },
        formatter: (p: { seriesName: string; value: (string | number)[] }) => {
          const [day, gained] = p.value;
          if (gained === "-" || day === undefined) return "";
          if (p.seriesName === "Agora") return String(day) === nowDay ? `<strong>${signed(Number(gained))} posições</strong> desde ${since}<br/><span style="opacity:.7">agora (${shortDay(String(day))}), ainda sem fechamento</span>` : "";
          if (p.seriesName === "Avanço") return `<strong>${signed(Number(gained))} posições</strong> desde ${since}<br/><span style="opacity:.7">fechamento de ${shortDay(String(day))}</span>`;
          return eventTooltip(String(day));
        },
      },
      xAxis: {
        type: "time",
        min: start,
        max: nowDay,
        axisLine: { show: true, lineStyle: { color: withAlpha(tokens.textColor, 0.12) } },
        axisTick: { show: false },
        splitLine: { show: false },
        axisLabel: {
          // Só as pontas: início do acompanhamento e hoje.
          customValues: start ? [Date.parse(`${start}T00:00:00`), Date.parse(`${nowDay}T00:00:00`)] : [],
          formatter: (v: number) => {
            const d = new Date(v);
            return `${String(d.getDate()).padStart(2, "0")}/${String(d.getMonth() + 1).padStart(2, "0")}`;
          },
          color: tokens.mutedColor,
          fontSize: 10,
          margin: 6,
          alignMinLabel: "left",
          alignMaxLabel: "right",
        },
      },
      yAxis: { type: "value", min: 0, max: Math.ceil(maxY * 1.25), show: false },
      series: [
        {
          type: "line",
          name: "Avanço",
          step: "end",
          data,
          connectNulls: false,
          showSymbol: false,
          lineStyle: { width: 2, color: tokens.primaryColor },
          itemStyle: { color: tokens.primaryColor },
          areaStyle: {
            color: new echarts.graphic.LinearGradient(0, 0, 0, 1, [
              { offset: 0, color: withAlpha(tokens.primaryColor, 0.34) },
              { offset: 1, color: withAlpha(tokens.primaryColor, 0.02) },
            ]),
            opacity: 1,
          },
          markArea: gaps.length
            ? { silent: true, itemStyle: { color: withAlpha(tokens.mutedColor, 0.1) }, label: { show: false }, data: gaps }
            : undefined,
          z: 2,
        },
        {
          type: "line",
          name: "Agora",
          data: pending,
          showSymbol: true,
          symbol: (_v: unknown, p: { dataIndex: number }) => (p.dataIndex === 1 ? "circle" : "none"),
          symbolSize: 8,
          lineStyle: { width: 1.5, type: [3, 3], color: withAlpha(tokens.primaryColor, 0.7) },
          itemStyle: { color: tokens.surfaceColor, borderColor: tokens.primaryColor, borderWidth: 2 },
          z: 3,
        },
        {
          type: "scatter",
          name: "Avanço registrado",
          symbol: "circle",
          symbolSize: 7,
          data: advances.map((e) => [e.day, gainedAt.get(e.day)!, e.gained]),
          itemStyle: { color: tokens.primaryColor, borderColor: tokens.surfaceColor, borderWidth: 1.5 },
          label: {
            show: true,
            position: "top",
            distance: 5,
            fontSize: 10,
            fontWeight: 800,
            color: tokens.primaryInkColor,
            formatter: (p: { value: (string | number)[] }) => signed(Number(p.value[2])),
          },
          labelLayout: { hideOverlap: true },
          z: 4,
        },
        {
          type: "scatter",
          name: "Alteração de objetivo",
          symbol: "diamond",
          symbolSize: 7,
          data: objectives.map((e) => [e.day, gainedAt.get(e.day)!]),
          itemStyle: { color: tokens.surfaceColor, borderColor: tokens.mutedColor, borderWidth: 1.5 },
          z: 3,
        },
      ],
    } as EChartsCoreOption;
  }, [model, nowDay, tokens, reduced]);

  const aria = useMemo(() => {
    const since = model.trackingSince ? shortDay(model.trackingSince) : "o início do acompanhamento";
    return `Posições conquistadas nos objetivos desde ${since}: ${model.gainedNow === null ? "sem dados" : signed(model.gainedNow)} até agora.`;
  }, [model]);

  return <MMKYUChart option={option} ariaLabel={aria} height={height} />;
}
