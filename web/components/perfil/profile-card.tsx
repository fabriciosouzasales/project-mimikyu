import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { cn } from "@/lib/utils";
import styles from "./profile.module.css";

/** Cartão de Meu perfil (CI-01A-PROFILE-UX-REFINEMENT-01): título com ícone, descrição curta e conteúdo. */
export function ProfileCard({
  id,
  icon: Icon,
  title,
  description,
  className,
  children,
}: {
  id?: string;
  icon: LucideIcon;
  title: string;
  description?: string;
  className?: string;
  children: ReactNode;
}) {
  const titleId = id ? `${id}-titulo` : undefined;
  return (
    <section id={id} aria-labelledby={titleId} className={cn(styles.card, className)}>
      <div className={styles.cardHead}>
        <span className={styles.cardIcon} aria-hidden="true">
          <Icon />
        </span>
        <div className="min-w-0">
          <h2 id={titleId} className={styles.cardTitle}>
            {title}
          </h2>
          {description && <p className={styles.cardDesc}>{description}</p>}
        </div>
      </div>
      {children}
    </section>
  );
}
