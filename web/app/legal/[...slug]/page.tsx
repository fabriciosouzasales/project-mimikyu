import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import path from "node:path";
import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { BrandLogo } from "@/components/brand-logo";
import { LegalDocument } from "@/components/legal/legal-document";
import { LEGAL_CATALOG, approvedSha, findBySlug } from "@/lib/legal/catalog";
import { parseMarkdown } from "@/lib/legal/markdown";

/**
 * Documentos legais publicados (CI-01B-3b): página pública, sem login, por versão (endereço estável). Em
 * produção só existem os textos aprovados (PUBLISHED_LEGAL_SHA256) cujo arquivo confere com o sha256
 * aprovado — qualquer divergência vira 404, nunca um texto diferente do publicado. Em desenvolvimento, os
 * textos ainda em preparação abrem para conferência.
 */

const PREVIEW = process.env.NODE_ENV !== "production";

function load(slug: string[]) {
  const entry = findBySlug(slug);
  if (!entry) return null;
  const raw = readFileSync(path.join(process.cwd(), "content", "legal", entry.file));
  const sha = createHash("sha256").update(raw).digest("hex");
  const approved = approvedSha(entry);
  if (approved !== sha && !PREVIEW) return null;
  return { entry, text: raw.toString("utf8"), sha, approved: approved === sha };
}

export function generateStaticParams() {
  return LEGAL_CATALOG.filter((e) => PREVIEW || approvedSha(e)).map((e) => ({ slug: e.slug }));
}

export const dynamicParams = false;

export async function generateMetadata({ params }: { params: Promise<{ slug: string[] }> }): Promise<Metadata> {
  const { slug } = await params;
  const doc = findBySlug(slug);
  return { title: doc ? `${doc.title} · MMKYU Collector` : "MMKYU Collector" };
}

export default async function LegalPage({ params }: { params: Promise<{ slug: string[] }> }) {
  const { slug } = await params;
  const doc = load(slug);
  if (!doc) notFound();
  return (
    <main className="min-h-dvh bg-background">
      <div className="mx-auto w-full max-w-3xl px-5 py-10 sm:py-14">
        <Link href="/" className="inline-flex" aria-label="MMKYU Collector">
          <BrandLogo className="h-7 w-auto" />
        </Link>
        {!doc.approved && (
          <p className="mt-6 rounded-lg border border-warning/40 bg-warning/10 px-4 py-2 text-sm text-warning">
            Pré-visualização local: texto ainda não aprovado para publicação.
          </p>
        )}
        <article className="mt-8">
          <LegalDocument blocks={parseMarkdown(doc.text)} />
        </article>
        <footer className="mt-12 border-t border-border pt-4 text-xs text-muted-foreground">
          <p>
            Versão {doc.entry.version} · Impressão digital (SHA-256) do texto: <span className="break-all font-mono">{doc.sha}</span>
          </p>
          <p className="mt-1">Dúvidas: suporte@mmkyu.com.br · Privacidade: privacidade@mmkyu.com.br</p>
        </footer>
      </div>
    </main>
  );
}
