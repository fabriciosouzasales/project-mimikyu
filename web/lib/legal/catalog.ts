// Documentos da Rede publicáveis (CI-01B-3b). O texto canônico é o arquivo em web/content/legal; o sha256
// desse arquivo é o content_sha256 publicado no banco (5418). Uma versão só é "aprovada no site" quando consta
// em PUBLISHED_LEGAL_SHA256 (gerado pelo build_5418.py, que recusa textos com [[CONFIRMAR…]]) — a outra metade
// da trava dupla é a versão PUBLISHED no banco.
// CI-OPEN-02: o registro passa a ser gerado pelo build_5429.py (versão 2026-12.2 de Termos e Política e a
// autorização opcional WISHLIST_MATCHING). Versões anteriores continuam no catálogo: endereço estável e
// compatibilidade com o banco antes da publicação (a versão vigente é sempre a PUBLISHED no banco).

import { PUBLISHED_LEGAL_SHA256 } from "./published.generated.ts";

export type LegalPurpose = "TERMS_OF_USE" | "PRIVACY_POLICY" | "AGE_DECLARATION" | "WISHLIST_MATCHING";

export type LegalEntry = {
  purpose: LegalPurpose;
  version: string;
  slug: string[];
  file: string;
  title: string;
};

export const LEGAL_CATALOG: readonly LegalEntry[] = [
  { purpose: "TERMS_OF_USE", version: "2026-12", slug: ["rede", "termos", "2026-12"], file: "rede-termos-2026-12.md", title: "Termos de participação da Rede" },
  { purpose: "PRIVACY_POLICY", version: "2026-12", slug: ["privacidade", "2026-12"], file: "privacidade-2026-12.md", title: "Política de privacidade" },
  { purpose: "AGE_DECLARATION", version: "2026-12", slug: ["rede", "maioridade", "2026-12"], file: "rede-maioridade-2026-12.md", title: "Declaração de maioridade" },
  { purpose: "TERMS_OF_USE", version: "2026-12.2", slug: ["rede", "termos", "2026-12.2"], file: "rede-termos-2026-12.2.md", title: "Termos de participação da Rede" },
  { purpose: "PRIVACY_POLICY", version: "2026-12.2", slug: ["privacidade", "2026-12.2"], file: "privacidade-2026-12.2.md", title: "Política de privacidade" },
  { purpose: "WISHLIST_MATCHING", version: "2026-12", slug: ["rede", "lista-de-desejos", "2026-12"], file: "rede-lista-desejos-2026-12.md", title: "Autorização de uso da Lista de Desejos na Rede" },
];

export function legalHref(e: LegalEntry): string {
  return `/legal/${e.slug.join("/")}`;
}

/** sha256 publicado (aprovado no site) do arquivo, ou null. */
export function approvedSha(e: LegalEntry, published: Readonly<Record<string, string>> = PUBLISHED_LEGAL_SHA256): string | null {
  return published[e.file] ?? null;
}

export function findBySlug(slug: readonly string[]): LegalEntry | null {
  return LEGAL_CATALOG.find((e) => e.slug.join("/") === slug.join("/")) ?? null;
}

/** Registro do site para a trava dupla (network-documents): finalidade → versão → endereço, só aprovados. */
export function approvedDocumentVersions(published: Readonly<Record<string, string>> = PUBLISHED_LEGAL_SHA256): Record<LegalPurpose, Record<string, string>> {
  const out: Record<LegalPurpose, Record<string, string>> = { TERMS_OF_USE: {}, PRIVACY_POLICY: {}, AGE_DECLARATION: {}, WISHLIST_MATCHING: {} };
  for (const e of LEGAL_CATALOG) if (approvedSha(e, published)) out[e.purpose][e.version] = legalHref(e);
  return out;
}
