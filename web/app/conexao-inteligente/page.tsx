import { redirect } from "next/navigation";

/** Entrada da seção Conexão Inteligente: hoje só Oportunidades (Solicitações e Conversas chegam com a CI-03). */
export default function ConexaoInteligentePage() {
  redirect("/conexao-inteligente/oportunidades");
}
