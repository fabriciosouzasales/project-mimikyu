// BUG-CATALOG-SEARCH-01 — normalização do termo antes de public.search_cards (4032).
//
// A função do banco compara o número da carta de forma EXATA e sensível a maiúsculas
// (collector_number sem zeros à esquerda = termo sem zeros à esquerda) e só entende "número/total"
// quando os DOIS lados são só dígitos. Por isso números alfanuméricos legítimos do Pokémon TCG
// (SWSH095, TG05, SV001, H1…) não eram achados nas formas que a própria tela exibe ou que o
// colecionador digita: "#SWSH095", "#SWSH095/307" ou "swsh095".
//
// Esta normalização só toca termos com cara de número de carta; nome e código de Set seguem
// intactos (no banco, nome e Set já comparam sem diferenciar maiúsculas):
//   1. remove "#" à esquerda ("#SWSH095" → "SWSH095", "#58/102" → "58/102");
//   2. "LETRAS+DÍGITOS/total" vira só o número ("SWSH095/307" → "SWSH095", "TG05/TG30" → "TG05") — o banco não casa
//      número alfanumérico com total; o número sozinho já identifica a carta no Set;
//   3. uma palavra com letras E dígitos vai para maiúsculas ("swsh095" → "SWSH095"), como os números
//      alfanuméricos são gravados no catálogo. Só dígitos ("25", "025", "58/102") ficam iguais.

/** Uma palavra só, com ao menos uma letra e um dígito (ex.: SWSH095, TG05, sv3pt5, Porygon2). */
const ALPHANUMERIC_TOKEN = /^(?=[^\s/]*[A-Za-z])(?=[^\s/]*\d)[A-Za-z0-9.-]+$/;
const DIGITS = /^\d+$/;

export function normalizeCardSearchQuery(raw: string): string {
  let q = raw.trim().replace(/^#+\s*/, "");
  if (q === "") return q;

  const slash = q.indexOf("/");
  if (slash > 0 && slash === q.lastIndexOf("/")) {
    const number = q.slice(0, slash).trim().replace(/^#+\s*/, "");
    const total = q.slice(slash + 1).trim();
    if (DIGITS.test(number) && DIGITS.test(total)) return `${number}/${total}`;
    if (ALPHANUMERIC_TOKEN.test(number) && /^[A-Za-z0-9]+$/.test(total)) q = number;
  }

  return ALPHANUMERIC_TOKEN.test(q) ? q.toUpperCase() : q;
}
