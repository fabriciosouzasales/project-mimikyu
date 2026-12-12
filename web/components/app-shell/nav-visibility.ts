// Regras puras de visibilidade do menu (sem ícones nem React), testáveis isoladamente.
// Decidem só o que MOSTRAR; cada página e cada função do banco continuam conferindo o acesso por conta própria.

export type VisibilityChild = { href: string; adminOnly?: boolean; moderatorOnly?: boolean };
export type VisibilitySection<C extends VisibilityChild = VisibilityChild> = {
  adminOnly?: boolean;
  networkOnly?: boolean;
  entryHref?: string;
  children?: C[];
};

/**
 * Seções visíveis: `adminOnly` exige administração e `networkOnly` exige participação efetiva na Rede (UI-D01).
 * CI-03c-2a (AUDIT-CORRECTION-01): um moderador sem administração vê uma seção administrativa só por causa dos
 * itens `moderatorOnly` dela — a seção entra direto no primeiro deles; os demais itens continuam ocultos.
 */
export function visibleSections<S extends VisibilitySection>(
  sections: S[],
  isAdmin: boolean,
  networkParticipant: boolean,
  isModerator: boolean,
): S[] {
  return sections.flatMap((section) => {
    if (section.networkOnly && !networkParticipant) return [];
    if (!section.adminOnly || isAdmin) return [section];
    const moderation = isModerator ? (section.children ?? []).find((child) => child.moderatorOnly) : undefined;
    return moderation ? [{ ...section, entryHref: moderation.href }] : [];
  });
}

/**
 * Itens visíveis: `moderatorOnly` depende só do papel de moderação (administração não basta); os demais itens de uma
 * seção administrativa, ou marcados `adminOnly`, exigem administração.
 */
export function visibleChildren<C extends VisibilityChild>(section: VisibilitySection<C>, isAdmin: boolean, isModerator: boolean): C[] {
  return (section.children ?? []).filter((child) =>
    child.moderatorOnly ? isModerator : isAdmin || (!child.adminOnly && !section.adminOnly),
  );
}
