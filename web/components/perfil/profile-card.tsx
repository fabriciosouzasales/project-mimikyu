import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { cn } from "@/lib/utils";
import styles from "./profile.module.css";

/** Cartão de Meu perfil e Configurações (CI-01A-PROFILE-UX-REFINEMENT-01, CI-01B-SETTINGS-UX-01): título com
 *  ícone, descrição curta, selo opcional à direita (`aside`) e conteúdo. */
export function ProfileCard({
  id,
  icon: Icon,
  title,
  description,
  className,
  aside,
  children,
}: {
  id?: string;
  icon: LucideIcon;
  title: string;
  description?: string;
  className?: string;
  aside?: ReactNode;
  children: ReactNode;
}) {
  const titleId = id ? `${id}-titulo` : undefined;
  return (
    <section id={id} aria-labelledby={titleId} className={cn(styles.card, className)}>
      <div className={styles.cardHead}>
        <span className={styles.cardIcon} aria-hidden="true">
          <Icon />
        </span>
        <div className="min-w-0 flex-1">
          <h2 id={titleId} className={styles.cardTitle}>
            {title}
          </h2>
          {description && <p className={styles.cardDesc}>{description}</p>}
        </div>
        {aside && <div className="shrink-0">{aside}</div>}
      </div>
      {children}
    </section>
  );
}
