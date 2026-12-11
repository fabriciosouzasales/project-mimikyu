// Carta em comum pronta para a tela (servidor): URL pública da imagem e legenda "SET · número".

import type { SupabaseClient } from "@supabase/supabase-js";
import { formatCollectorNumber } from "@/lib/colecoes/acervo";
import type { RequestCard } from "./requests-core";

export type CardView = {
  cardName: string;
  caption: string;
  variantLabel: string | null;
  languageCode: string | null;
  conditionCode: string;
  imageUrl: string | null;
};

export function cardViewFromRequestCard(supabase: SupabaseClient, c: RequestCard | null): CardView | null {
  if (!c) return null;
  const publicUrl = (path: string | null) => (path ? supabase.storage.from("card-front").getPublicUrl(path).data.publicUrl : null);
  return {
    cardName: c.cardName,
    caption: [c.cardSetCode.toUpperCase(), c.collectorNumber ? formatCollectorNumber(c.collectorNumber, c.collectorTotal) : null].filter(Boolean).join(" · "),
    variantLabel: c.variantLabel,
    languageCode: c.languageCode,
    conditionCode: c.conditionCode,
    imageUrl: publicUrl(c.imagePathPt) ?? publicUrl(c.imagePathEn),
  };
}
