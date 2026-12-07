// Documentos legais publicados (CI-01B-3b) — leitor mínimo do subconjunto de Markdown usado nos textos de
// web/content/legal: títulos (#, ##, ###), parágrafos, listas (- e 1.), citação (>), tabela (| … |),
// negrito (**…**) e código (`…`). Puro, sem dependência: o texto canônico é o arquivo .md (o sha256 publicado
// no banco é o desse arquivo); a página só o apresenta.

export type Inline = { kind: "text" | "strong" | "code"; text: string };
export type Block =
  | { kind: "heading"; level: 1 | 2 | 3; text: Inline[] }
  | { kind: "paragraph"; text: Inline[] }
  | { kind: "list"; ordered: boolean; items: Inline[][] }
  | { kind: "quote"; text: Inline[] }
  | { kind: "table"; header: Inline[][]; rows: Inline[][][] };

export function parseInline(src: string): Inline[] {
  const out: Inline[] = [];
  const re = /\*\*(.+?)\*\*|`([^`]+)`/g;
  let last = 0;
  for (let m = re.exec(src); m; m = re.exec(src)) {
    if (m.index > last) out.push({ kind: "text", text: src.slice(last, m.index) });
    out.push(m[1] !== undefined ? { kind: "strong", text: m[1] } : { kind: "code", text: m[2]! });
    last = m.index + m[0].length;
  }
  if (last < src.length) out.push({ kind: "text", text: src.slice(last) });
  return out;
}

const cells = (line: string) => line.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map((c) => parseInline(c.trim()));

export function parseMarkdown(src: string): Block[] {
  const lines = src.replace(/\r\n/g, "\n").split("\n");
  const blocks: Block[] = [];
  let i = 0;
  while (i < lines.length) {
    const line = lines[i]!;
    if (line.trim() === "") {
      i++;
      continue;
    }
    const h = /^(#{1,3}) (.+)$/.exec(line);
    if (h) {
      blocks.push({ kind: "heading", level: h[1]!.length as 1 | 2 | 3, text: parseInline(h[2]!) });
      i++;
      continue;
    }
    if (line.startsWith("|")) {
      const rows: string[] = [];
      while (i < lines.length && lines[i]!.startsWith("|")) rows.push(lines[i++]!);
      const body = rows.slice(2).map(cells);
      blocks.push({ kind: "table", header: cells(rows[0]!), rows: body });
      continue;
    }
    if (line.startsWith("> ")) {
      const parts: string[] = [];
      while (i < lines.length && lines[i]!.startsWith("> ")) parts.push(lines[i++]!.slice(2));
      blocks.push({ kind: "quote", text: parseInline(parts.join(" ")) });
      continue;
    }
    const ul = /^- (.+)$/.exec(line);
    const ol = /^\d+\. (.+)$/.exec(line);
    if (ul || ol) {
      const ordered = !!ol;
      const items: Inline[][] = [];
      while (i < lines.length) {
        const m = (ordered ? /^\d+\. (.+)$/ : /^- (.+)$/).exec(lines[i]!);
        if (m) {
          items.push(parseInline(m[1]!));
          i++;
        } else if (/^ {2,}\S/.test(lines[i]!) && items.length) {
          const last = items[items.length - 1]!;
          last.push({ kind: "text", text: " " }, ...parseInline(lines[i]!.trim()));
          i++;
        } else break;
      }
      blocks.push({ kind: "list", ordered, items });
      continue;
    }
    const para: string[] = [];
    while (i < lines.length && lines[i]!.trim() !== "" && !/^(#{1,3} |\||> |- |\d+\. )/.test(lines[i]!)) para.push(lines[i++]!.trim());
    blocks.push({ kind: "paragraph", text: parseInline(para.join(" ")) });
  }
  return blocks;
}

/** Marcador de informação ainda não confirmada pelo proprietário: texto com ele não pode ser publicado. */
export const UNCONFIRMED_MARKER = "[[CONFIRMAR";
export function hasUnconfirmed(src: string): boolean {
  return src.includes(UNCONFIRMED_MARKER);
}
