"use client";

import { useRouter } from "next/navigation";
import { type ReactNode, useEffect } from "react";

/**
 * INC-P8-P9-01 — entrada que leva direto à única coleção ("Meu progresso" / "Minha coleção").
 *
 * Antes: `redirect()` do servidor. As duas entradas ficam sob um `loading.tsx`, então o redirect
 * acontecia depois do esqueleto já enviado e, no navegador, a fronteira de redirect do Next não
 * renderiza nada até a rota de destino responder. Como o AppShell está dentro da página, a tela
 * inteira ficava vazia (fundo escuro) — de ~1 s a vários segundos em desenvolvimento.
 *
 * Agora: a entrada mostra o esqueleto da página de destino e troca a URL (`replace`, sem entrada
 * nova no histórico). O conteúdo visível nunca some durante a troca. Mesmo destino, mesma regra.
 */
export function EntryRedirect({ href, children }: { href: string; children: ReactNode }) {
  const router = useRouter();
  useEffect(() => {
    router.replace(href);
  }, [router, href]);
  return <>{children}</>;
}
