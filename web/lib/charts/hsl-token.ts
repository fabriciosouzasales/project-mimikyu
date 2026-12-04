/**
 * Token de cor do Design System ("37 68% 58%", formato de `app/globals.css`) → cor que o zrender
 * (ECharts) consegue interpretar: "hsl(37, 68%, 58%)". O parser do zrender não entende a sintaxe de
 * espaços do CSS ("hsl(37 68% 58%)") e devolve `undefined`, o que quebra qualquer transição animada
 * de cor com "Cannot read properties of undefined (reading 'length')" (DASH-V1-04B, causa comprovada).
 * Valores fora do padrão de três partes (ex.: com "/ alfa") são repassados como estão.
 */
export function zrenderHsl(raw: string): string {
  const value = raw.trim();
  const parts = value.split(/\s+/);
  return parts.length === 3 && !value.includes("/") ? `hsl(${parts.join(", ")})` : `hsl(${value})`;
}

/** "hsl(37, 68%, 58%)" → "hsla(37, 68%, 58%, a)"; hex de 6 dígitos → "#rrggbbAA"; outros, sem mudança. */
export function withAlpha(color: string, alpha: number): string {
  if (color.startsWith("#") && color.length === 7) return `${color}${Math.round(alpha * 255).toString(16).padStart(2, "0")}`;
  return color.startsWith("hsl(") ? `hsla(${color.slice(4, -1)}, ${alpha})` : color;
}
