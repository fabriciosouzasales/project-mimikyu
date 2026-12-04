"use client";

import { useEffect, useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import * as echarts from "echarts/core";
import { BarChart, TreemapChart } from "echarts/charts";
import { GridComponent, TooltipComponent } from "echarts/components";
import type { EChartsCoreOption } from "echarts/core";
import { MMKYUChart, useChartTokens } from "@/components/charts/mmkyu-chart";
import { withAlpha } from "@/lib/charts/hsl-token";

// ADR-033: cada consumidor registra só o que a própria `option` usa.
echarts.use([BarChart, TreemapChart, GridComponent, TooltipComponent]);

/**
 * DASH-V1-04B — "Completude comparada" compacta do painel Coleções (Client Component só na folha;
 * o servidor entrega as linhas prontas). Clique leva às faltantes; teclado e leitor de tela usam a
 * lista de links equivalente renderizada pelo servidor.
 */

export type CompareDatum = {
  id: string;
  /** Código da coleção ("ME1") — `code`, não `label` (chave reservada do ECharts nos itens). */
  code: string;
  name: string;
  policy: string;
  /** Percentual exato (0–100) — altura da coluna. */
  value: number;
  /** Percentual exibido (truncado, nunca "100%" incompleto). */
  pctText: string;
  satisfied: number;
  total: number;
  missing: number;
  highlight: boolean;
  href: string;
};

const N = new Intl.NumberFormat("pt-BR");

function useReducedMotion(): boolean {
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

function escapeHtml(text: string | null | undefined): string {
  return (text ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);
}

/**
 * Mini-colunas: uma escala (trilho de 0–100% ao fundo), colunas finas com teto de largura, sem eixo
 * Y nem grade. Só a coluna em destaque (incompleta de maior percentual — a mesma regra da Visão
 * geral) leva o percentual escrito e o dourado; as demais mostram o valor sob demanda (tooltip).
 */
export function CompareColumns({ data, ariaLabel, height }: { data: CompareDatum[]; ariaLabel: string; height: number }) {
  const tokens = useChartTokens();
  const reduced = useReducedMotion();
  const router = useRouter();
  const option = useMemo<EChartsCoreOption>(
    () => ({
      // Gráfico estreito (celular): códigos inclinados para não se sobreporem.
      media: [{ query: { maxWidth: 440 }, option: { grid: { bottom: 34 }, xAxis: { axisLabel: { rotate: 50, margin: 6 } } } }],
      animation: !reduced,
      animationDuration: 400,
      animationDurationUpdate: 0,
      // Margens explícitas (sem `containLabel`, que no ECharts 6 exige módulo legado).
      grid: { left: 4, right: 4, top: 18, bottom: 20 },
      tooltip: {
        trigger: "item",
        backgroundColor: tokens.surfaceColor,
        borderColor: tokens.borderColor,
        textStyle: { color: tokens.textColor, fontSize: 12 },
        formatter: (p: { data: CompareDatum }) => {
          const d = p.data;
          return `<strong>${escapeHtml(d.code)}</strong> · ${escapeHtml(d.name)}<br/>${d.pctText} · ${N.format(d.satisfied)} de ${N.format(d.total)} posições<br/><span style="opacity:.7">${d.missing > 0 ? `faltam ${N.format(d.missing)}` : "completa"} · ${escapeHtml(d.policy)}</span>`;
        },
      },
      xAxis: {
        type: "category",
        data: data.map((d) => d.code),
        axisLine: { show: false },
        axisTick: { show: false },
        axisLabel: {
          interval: 0,
          fontSize: 9,
          fontWeight: 600,
          color: tokens.mutedColor,
          margin: 7,
          rich: { hi: { fontSize: 9, fontWeight: 800, color: tokens.textColor } },
          formatter: (value: string, index: number) => (data[index]?.highlight ? `{hi|${value}}` : value),
        },
      },
      yAxis: { type: "value", min: 0, max: 100, show: false },
      series: [
        {
          type: "bar",
          barWidth: "52%",
          barMaxWidth: 22,
          showBackground: true,
          backgroundStyle: { color: withAlpha(tokens.textColor, 0.07), borderRadius: 999 },
          itemStyle: { borderRadius: 999 },
          label: {
            show: true,
            position: "top",
            distance: 4,
            fontSize: 10,
            fontWeight: 800,
            color: tokens.primaryInkColor,
            formatter: (p: { data: CompareDatum }) => (p.data.highlight ? p.data.pctText : ""),
          },
          cursor: "pointer",
          data: data.map((d) => ({
            ...d,
            itemStyle: { color: d.highlight ? tokens.primaryColor : withAlpha(tokens.textColor, 0.62) },
          })),
        },
      ],
    }),
    [data, tokens, reduced],
  );
  return (
    <MMKYUChart
      option={option}
      ariaLabel={ariaLabel}
      height={height}
      onClick={(params) => {
        const href = params.data?.href;
        if (href) router.push(href);
      }}
    />
  );
}

export type MissingDatum = { id: string; code: string; name: string; missing: number; shareText: string; href: string };

/**
 * DASH-V1-04C — alternativa "Mapa" de "Onde estão as faltantes": treemap COMPACTO (altura fixa
 * pequena), área proporcional às posições faltantes; uma matiz dourada em intensidades; rótulo só
 * quando o bloco comporta (blocos pequenos: valor no tooltip e na lista de links equivalente).
 */
export function MissingTreemap({ data, ariaLabel, height }: { data: MissingDatum[]; ariaLabel: string; height: number }) {
  const tokens = useChartTokens();
  const reduced = useReducedMotion();
  const router = useRouter();
  const option = useMemo<EChartsCoreOption>(() => {
    const max = Math.max(1, ...data.map((d) => d.missing));
    return {
      animation: !reduced,
      animationDuration: 400,
      animationDurationUpdate: 0,
      tooltip: {
        backgroundColor: tokens.surfaceColor,
        borderColor: tokens.borderColor,
        textStyle: { color: tokens.textColor, fontSize: 12 },
        // O nó raiz do treemap (vãos entre os blocos) também dispara o tooltip, sem `code`: ignorado.
        formatter: (p: { data?: Partial<MissingDatum> }) =>
          p.data?.code
            ? `<strong>${escapeHtml(p.data.code)}</strong> · ${escapeHtml(p.data.name ?? "")}<br/>faltam ${N.format(p.data.missing ?? 0)} posições · ${p.data.shareText ?? ""}`
            : "",
      },
      series: [
        {
          type: "treemap",
          left: 0,
          right: 0,
          top: 0,
          bottom: 0,
          roam: false,
          nodeClick: false,
          breadcrumb: { show: false },
          cursor: "pointer",
          // O treemap desenha, sob cada bloco, um fundo na cor da borda (padrão #fff): com blocos
          // translúcidos isso aparecia como branco. Borda e raiz transparentes — os vãos e as
          // transparências mostram o próprio cartão, nos dois temas.
          itemStyle: { borderWidth: 0, borderColor: "transparent", gapWidth: 3, borderRadius: 8 },
          levels: [{ itemStyle: { color: "transparent", borderColor: "transparent", borderWidth: 0, gapWidth: 3 } }],
          label: {
            show: true,
            position: "insideTopLeft",
            padding: [6, 8],
            overflow: "truncate",
            formatter: (p: { data?: Partial<MissingDatum> }) => (p.data?.code ? `{code|${p.data.code}}\n{num|${N.format(p.data.missing ?? 0)}}` : ""),
            rich: { code: { fontSize: 10, fontWeight: 700, lineHeight: 13 }, num: { fontSize: 13, fontWeight: 800, lineHeight: 17 } },
          },
          upperLabel: { show: false },
          data: data.map((d) => {
            // Dourado translúcido sobre o cartão: blocos menores quase no tom da superfície (texto do
            // tema), o maior em dourado cheio (texto escuro fixo, legível nos dois temas).
            const alpha = 0.16 + 0.72 * Math.sqrt(d.missing / max);
            return {
              ...d,
              value: d.missing,
              itemStyle: { color: withAlpha(tokens.primaryColor, alpha) },
              label: { color: alpha > 0.6 ? "hsla(30, 35%, 9%, 0.9)" : tokens.textColor },
            };
          }),
        },
      ],
    };
  }, [data, tokens, reduced]);
  return (
    <MMKYUChart
      option={option}
      ariaLabel={ariaLabel}
      height={height}
      onClick={(params) => {
        const href = params.data?.href;
        if (href) router.push(href);
      }}
    />
  );
}
