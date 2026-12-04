"use client";

import { useEffect, useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import * as echarts from "echarts/core";
import { TreemapChart } from "echarts/charts";
import { TooltipComponent } from "echarts/components";
import type { EChartsCoreOption } from "echarts/core";
import { MMKYUChart, useChartTokens } from "@/components/charts/mmkyu-chart";
import { withAlpha } from "@/lib/charts/hsl-token";

// ADR-033: cada consumidor registra só o que a própria `option` usa.
echarts.use([TreemapChart, TooltipComponent]);

export type SetTreemapDatum = { id: string; code: string; name: string; copies: number; items: number; shareText: string; href: string };

const N = new Intl.NumberFormat("pt-BR");

function escapeHtml(text: string | null | undefined): string {
  return (text ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);
}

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

/**
 * DASH-V1-05 — "Onde está o acervo": treemap COMPACTO dos Card Sets, área = exemplares físicos.
 * Mesma linguagem do mapa de faltantes do painel Coleções (dourado translúcido por intensidade,
 * raiz e bordas transparentes, rótulo só quando cabe, tooltip só nos blocos). Clique abre o Meu
 * acervo filtrado pelo Card Set; teclado e leitor de tela usam a lista de links equivalente.
 */
export function SetTreemap({ data, ariaLabel, height }: { data: SetTreemapDatum[]; ariaLabel: string; height: number }) {
  const tokens = useChartTokens();
  const reduced = useReducedMotion();
  const router = useRouter();
  const option = useMemo<EChartsCoreOption>(() => {
    const max = Math.max(1, ...data.map((d) => d.copies));
    return {
      animation: !reduced,
      animationDuration: 400,
      animationDurationUpdate: 0,
      tooltip: {
        backgroundColor: tokens.surfaceColor,
        borderColor: tokens.borderColor,
        textStyle: { color: tokens.textColor, fontSize: 12 },
        formatter: (p: { data?: Partial<SetTreemapDatum> }) =>
          p.data?.code
            ? `<strong>${escapeHtml(p.data.code)}</strong> · ${escapeHtml(p.data.name)}<br/>${N.format(p.data.copies ?? 0)} exemplares · ${p.data.shareText ?? ""}<br/><span style="opacity:.7">${N.format(p.data.items ?? 0)} itens diferentes</span>`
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
          itemStyle: { borderWidth: 0, borderColor: "transparent", gapWidth: 3, borderRadius: 8 },
          levels: [{ itemStyle: { color: "transparent", borderColor: "transparent", borderWidth: 0, gapWidth: 3 } }],
          label: {
            show: true,
            position: "insideTopLeft",
            padding: [6, 8],
            overflow: "truncate",
            formatter: (p: { data?: Partial<SetTreemapDatum> }) => (p.data?.code ? `{code|${p.data.code}}\n{num|${N.format(p.data.copies ?? 0)}}` : ""),
            rich: { code: { fontSize: 10, fontWeight: 700, lineHeight: 13 }, num: { fontSize: 13, fontWeight: 800, lineHeight: 17 } },
          },
          upperLabel: { show: false },
          data: data.map((d) => {
            const alpha = 0.16 + 0.72 * Math.sqrt(d.copies / max);
            return {
              ...d,
              value: d.copies,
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
