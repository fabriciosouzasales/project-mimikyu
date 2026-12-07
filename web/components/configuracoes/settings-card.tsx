import type { ReactNode } from "react";
import { cn } from "@/lib/utils";

/**
 * Cartão de Configurações (CI-01B-3a, referência visual do proprietário: configurações do Vercel).
 * Corpo com título, descrição e conteúdo; rodapé em faixa discreta com orientação à esquerda e a ação
 * principal à direita. Sem estado: serve a páginas do servidor e a componentes do cliente.
 */
export function SettingsCard({
  id,
  title,
  description,
  badge,
  children,
  footer,
  action,
  className,
}: {
  id?: string;
  title: string;
  description?: string;
  badge?: ReactNode;
  children?: ReactNode;
  footer?: ReactNode;
  action?: ReactNode;
  className?: string;
}) {
  const titleId = id ? `${id}-titulo` : undefined;
  return (
    <section
      id={id}
      aria-labelledby={titleId}
      className={cn("scroll-mt-24 overflow-hidden rounded-xl border border-border bg-surface shadow-subtle", className)}
    >
      <div className="px-5 py-5 sm:px-6">
        <div className="flex items-start justify-between gap-3">
          <h2 id={titleId} className="font-heading text-lg font-semibold leading-tight text-foreground">
            {title}
          </h2>
          {badge && <div className="shrink-0">{badge}</div>}
        </div>
        {description && <p className="mt-1.5 text-sm text-muted-foreground">{description}</p>}
        {children && <div className="mt-5">{children}</div>}
      </div>
      {(footer || action) && (
        <div className="flex min-h-[3.25rem] flex-wrap items-center justify-between gap-x-4 gap-y-2 border-t border-border bg-surface-muted/60 px-5 py-2.5 sm:px-6">
          <div className="min-w-0 text-sm text-muted-foreground">{footer}</div>
          {action && <div className="ml-auto flex shrink-0 flex-wrap items-center gap-2">{action}</div>}
        </div>
      )}
    </section>
  );
}
