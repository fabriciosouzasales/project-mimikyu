"use client";

import { useEffect, useMemo, useState } from "react";
import * as echarts from "echarts/core";
import { LineChart, ScatterChart } from "echarts/charts";
import { DataZoomComponent, GridComponent, MarkAreaComponent, TooltipComponent } from "echarts/components";
import type { EChartsCoreOption } from "echarts/core";
import { MMKYUChart, useChartTokens } from "@/components/charts/mmkyu-chart";
import type { EvolutionModel } from "@/lib/pokedex/evolution";
import { evolutionChartAria, evolutionChartOption } from "@/lib/pokedex/evolution-chart";

// ADR-033: cada consumidor registra só o que a própria `option` usa.
// DataZoom: janela ajustável no histórico longo (> 180 dias), sobre os mesmos fechamentos.
echarts.use([LineChart, ScatterChart, GridComponent, TooltipComponent, MarkAreaComponent, DataZoomComponent]);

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
 * P8-H — gráfico da evolução (completo ou compacto) sobre o `MMKYUChart` (SVG, tema claro/escuro).
 * `nowDay` vem do servidor (mesmo instante da leitura), para o ponto "agora" não depender do relógio do navegador.
 */
export function EvolutionChart({ model, nowDay, compact = false, height }: { model: EvolutionModel; nowDay: string; compact?: boolean; height: number }) {
  const reduced = usePrefersReducedMotion();
  const tokens = useChartTokens();
  const option = useMemo(
    () => evolutionChartOption(model, { nowDay, tokens, compact, animate: !reduced }) as EChartsCoreOption,
    [model, nowDay, tokens, compact, reduced],
  );
  return <MMKYUChart option={option} ariaLabel={evolutionChartAria(model)} height={height} />;
}
