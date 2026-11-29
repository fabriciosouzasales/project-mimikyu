import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { AppShell } from "@/components/app-shell/app-shell";
import { PokedexCollectionScreen } from "@/components/colecoes/colecoes/pokedex-collection-screen";
import { SharedCollectionScreen } from "@/components/colecoes/sharing/shared-collection-screen";
import { Pokeball } from "@/components/icons/pokeball-icon";
import { getMyBinderIdentity, getMyCollectionBinder } from "@/lib/colecoes/binder-queries";
import { collectionHref, isCollectionId } from "@/lib/colecoes/colecoes";
import { getMyCollection } from "@/lib/colecoes/colecoes-queries";
import { isPokedexCollection } from "@/lib/colecoes/pokedex";
import { myPokedexCollectionHref } from "@/lib/pokedex/my-collection";
import { createClient } from "@/lib/supabase/server";
import { getCachedUser, getCachedUserProfile } from "@/lib/supabase/request-auth-cache";

export const metadata: Metadata = { title: "Minha coleção · Pokédex", robots: { index: false, follow: false } };

/** Volta do topo: a Pokédex Nacional (P7-03). */
const BACK = { href: "/pokedex", label: "Pokédex Nacional" };

/**
 * Pokédex P7 — uma coleção Pokédex aberta DENTRO do módulo Pokédex (P7-03, P7-04, P7-05).
 *
 * Mesmas telas da Collection, sem segunda implementação: o titular vê `PokedexCollectionScreen`
 * (as mesmas leituras e ações de `/colecoes/colecoes/[id]`); quem participa vê
 * `SharedCollectionScreen` (as mesmas de `/colecoes/compartilhada/[id]`, VIEWER e EDITOR).
 * Acesso e papel continuam decididos só pelo banco (R1 devolve a coleção apenas ao titular;
 * 5312 decide a participação). Muda só a navegação: filtros e busca ficam neste endereço e o
 * topo volta à Pokédex Nacional. Coleção que não é Pokédex segue para a página de sempre.
 */
export default async function MinhaColecaoPokedexItemPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const [{ id }, query] = await Promise.all([params, searchParams]);
  if (!isCollectionId(id)) notFound();
  const collectionId = id.toLowerCase();
  const basePath = myPokedexCollectionHref(collectionId);

  const {
    data: { user },
  } = await getCachedUser();
  if (!user) redirect("/login");
  void getCachedUserProfile().catch(() => {});

  const supabase = await createClient();
  const [summary, binderRead, binderIdentity] = await Promise.all([
    getMyCollection(supabase, collectionId),
    getMyCollectionBinder(supabase, collectionId),
    getMyBinderIdentity(supabase, collectionId),
  ]);

  // Titular (R1 só devolve a coleção a quem a possui).
  if (summary) {
    if (!isPokedexCollection(summary)) redirect(collectionHref(collectionId));
    const binder = binderRead ? { ...binderRead, identity: binderIdentity } : null;
    return (
      <AppShell title={summary.name} icon={Pokeball}>
        <PokedexCollectionScreen
          collectionId={collectionId}
          summary={summary}
          binder={binder}
          query={query}
          userId={user.id}
          basePath={basePath}
          backLink={BACK}
        />
      </AppShell>
    );
  }
  // Falha de leitura do titular: não presume participação nem vazio.
  if (summary === null) throw new Error("Leitura da coleção indisponível");

  // Não é titular: participante (VIEWER/EDITOR) — ou vitrine pública/404, decididos pelo banco.
  return (
    <SharedCollectionScreen
      collectionId={collectionId}
      query={query}
      icon={Pokeball}
      basePath={basePath}
      backLink={BACK}
      ownerHref={basePath}
      requirePolicy="REFERENCE_POSITION"
    />
  );
}
