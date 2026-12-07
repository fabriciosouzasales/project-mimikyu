// Apresentação de um documento legal publicado (CI-01B-3b). Servidor, sem estado: blocos do leitor mínimo
// (lib/legal/markdown.ts) com a tipografia do produto. Marcadores [[CONFIRMAR…]] (só em desenvolvimento)
// aparecem destacados.

import type { Block, Inline } from "@/lib/legal/markdown";
import { cn } from "@/lib/utils";

function Text({ parts }: { parts: Inline[] }) {
  return (
    <>
      {parts.map((p, i) =>
        p.kind === "strong" ? (
          <strong key={i} className="font-semibold text-foreground">
            {p.text}
          </strong>
        ) : p.kind === "code" ? (
          <code key={i} className="rounded bg-surface-muted px-1 py-0.5 font-mono text-[0.85em]">
            {p.text}
          </code>
        ) : (
          <Fragmented key={i} text={p.text} />
        ),
      )}
    </>
  );
}

function Fragmented({ text }: { text: string }) {
  const parts = text.split(/(\[\[CONFIRMAR[^\]]*\]\])/g);
  return (
    <>
      {parts.map((t, i) =>
        t.startsWith("[[CONFIRMAR") ? (
          <mark key={i} className="rounded bg-warning/20 px-1 text-warning">
            {t}
          </mark>
        ) : (
          <span key={i}>{t}</span>
        ),
      )}
    </>
  );
}

export function LegalDocument({ blocks }: { blocks: Block[] }) {
  return (
    <div className="space-y-4 text-[15px] leading-relaxed text-foreground/90">
      {blocks.map((b, i) => {
        switch (b.kind) {
          case "heading":
            return b.level === 1 ? (
              <h1 key={i} className="font-heading text-2xl font-semibold leading-tight text-foreground sm:text-3xl">
                <Text parts={b.text} />
              </h1>
            ) : b.level === 2 ? (
              <h2 key={i} className="pt-4 font-heading text-lg font-semibold text-foreground">
                <Text parts={b.text} />
              </h2>
            ) : (
              <h3 key={i} className="pt-2 text-base font-semibold text-foreground">
                <Text parts={b.text} />
              </h3>
            );
          case "paragraph":
            return (
              <p key={i}>
                <Text parts={b.text} />
              </p>
            );
          case "quote":
            return (
              <blockquote key={i} className="rounded-lg border border-primary/30 bg-primary/[0.05] px-4 py-3 text-foreground">
                <Text parts={b.text} />
              </blockquote>
            );
          case "list": {
            const Tag = b.ordered ? "ol" : "ul";
            return (
              <Tag key={i} className={cn("space-y-1.5 pl-5", b.ordered ? "list-decimal" : "list-disc")}>
                {b.items.map((it, j) => (
                  <li key={j}>
                    <Text parts={it} />
                  </li>
                ))}
              </Tag>
            );
          }
          case "table":
            return (
              <div key={i} className="overflow-x-auto rounded-lg border border-border">
                <table className="w-full min-w-[32rem] border-collapse text-left text-sm">
                  <thead className="bg-surface-muted/60">
                    <tr>
                      {b.header.map((c, j) => (
                        <th key={j} scope="col" className="border-b border-border px-3 py-2 font-semibold text-foreground">
                          <Text parts={c} />
                        </th>
                      ))}
                    </tr>
                  </thead>
                  <tbody>
                    {b.rows.map((r, j) => (
                      <tr key={j} className="border-b border-border/60 last:border-0">
                        {r.map((c, k) => (
                          <td key={k} className="px-3 py-2 align-top">
                            <Text parts={c} />
                          </td>
                        ))}
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            );
        }
      })}
    </div>
  );
}
