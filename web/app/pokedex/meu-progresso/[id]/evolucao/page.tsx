import { notFound, permanentRedirect } from "next/navigation";
import { isCollectionId } from "@/lib/colecoes/colecoes";
import { myPokedexEvolutionHref } from "@/lib/pokedex/evolution";

/**
 * Pokédex P8-UX — o histórico (P8-H) passou a ser nativo de "Meu progresso" (decisão do
 * proprietário). Esta rota antiga só redireciona para a seção "Sua jornada no tempo", onde a
 * titularidade e as leituras são conferidas. Nada é lido aqui.
 */
export default async function MinhaEvolucaoRedirect({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!isCollectionId(id)) notFound();
  permanentRedirect(myPokedexEvolutionHref(id.toLowerCase()));
}
