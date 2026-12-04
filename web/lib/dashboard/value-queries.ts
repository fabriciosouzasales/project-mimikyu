import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import { readAcervoShowcase } from "./overview-queries";

/**
 * Dashboard do Colecionador — DASH-V1-07A: leitura do painel Valor. **Nenhuma SQL nova e nenhuma
 * leitura a mais**: reaproveita `readAcervoShowcase` (a MESMA leitura única da Visão geral —
 * 5160 + 5159 + 3989, com `React.cache` por requisição), que já devolve R1-C, R1-F e o inventário
 * com preços por item. Os cinco blocos do painel compartilham a leitura; o painel Valor e a Visão
 * geral nunca são montados na mesma requisição (`?painel=`), então não há leitura duplicada.
 * Sem chamada a fornecedor externo durante a renderização (preços e PTAX já estão no banco).
 */
export const readValuePanel = cache(async () => {
  const startedAt = Date.now();
  const showcase = await readAcervoShowcase();
  if (!showcase) return null;
  const supabase = await createClient();
  // Miniaturas: mesma origem pública das imagens do Meu acervo e do Top 10 (bucket `card-front`); URL local, sem rede.
  const artUrl = (path: string | null) => (path ? (supabase.storage.from("card-front").getPublicUrl(path).data.publicUrl ?? null) : null);
  const at = new Date();
  console.info(JSON.stringify({ scope: "dashboard.valor", ms: Date.now() - startedAt, items: showcase.inventory.distinctItems, priced: showcase.value !== null }));
  return { ...showcase, artUrl, at };
});
