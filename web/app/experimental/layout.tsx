import type { ReactNode } from "react";
import { notFound } from "next/navigation";

/**
 * V1-15 · B7 (NS-19): rotas experimentais (spikes de prova visual) ficam fora do
 * deploy. Em build de produção respondem 404 — inclusive `next start` local —,
 * a menos que `MMKYU_EXPERIMENTAL_ROUTES=on` seja definida de propósito.
 * No `npm run dev` continuam disponíveis para consulta.
 */
export default function ExperimentalLayout({ children }: { children: ReactNode }) {
  if (process.env.NODE_ENV === "production" && process.env.MMKYU_EXPERIMENTAL_ROUTES?.trim().toLowerCase() !== "on") {
    notFound();
  }
  return children;
}
