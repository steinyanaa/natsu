import { initKf8File, initMobiFile } from "@lingo-reader/mobi-parser";
import type { ParsedTextDocument, TocItem } from "../types";

const ALLOWED_TAGS = new Set([
  "p", "div", "span", "br", "hr", "a", "img", "em", "strong", "b", "i", "u", "s",
  "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "pre", "code", "ul", "ol", "li",
  "table", "thead", "tbody", "tr", "th", "td", "caption", "col", "colgroup",
  "figure", "figcaption", "ruby", "rt", "rp", "sup", "sub",
]);

const ALLOWED_ATTRS: Record<string, Set<string>> = {
  a:   new Set(["href", "title"]),
  img: new Set(["src", "alt", "width", "height"]),
  "*": new Set(["class", "id", "style", "lang", "dir"]),
};

function sanitizeNode(node: Element): void {
  for (const child of [...node.childNodes]) {
    if (child.nodeType !== Node.ELEMENT_NODE) continue;
    const el = child as Element;
    const tag = el.tagName.toLowerCase();
    if (!ALLOWED_TAGS.has(tag)) {
      node.removeChild(el);
      continue;
    }
    for (const attr of [...el.attributes]) {
      const tagAllowed = ALLOWED_ATTRS[tag] ?? new Set<string>();
      const globalAllowed = ALLOWED_ATTRS["*"] ?? new Set<string>();
      if (!tagAllowed.has(attr.name) && !globalAllowed.has(attr.name)) {
        el.removeAttribute(attr.name);
        continue;
      }
      if ((attr.name === "href" || attr.name === "src") &&
          /^\s*(javascript|data):/i.test(attr.value)) {
        el.removeAttribute(attr.name);
      }
    }
    sanitizeNode(el);
  }
}

const BLOB_URL_REGEX = /blob:[^\s"'()<>`]+/gi;

function extractBlobUrls(text: string): string[] {
  return text.match(BLOB_URL_REGEX) ?? [];
}

function cleanHtml(html: string): string {
  const doc = new DOMParser().parseFromString(html, "text/html");
  sanitizeNode(doc.body);
  return doc.body.innerHTML;
}

function flattenToc(items: Array<{ label: string; href: string; children?: unknown[] }>): TocItem[] {
  return items.map((item, index) => ({
    id: item.href || `mobi-${index + 1}`,
    label: item.label || `Chapter ${index + 1}`,
    href: item.href,
    children: Array.isArray(item.children)
      ? flattenToc(item.children as Array<{ label: string; href: string; children?: unknown[] }>)
      : undefined
  }));
}

export async function parseMobiDocument(
  bytes: ArrayBuffer,
  fallbackTitle: string
): Promise<ParsedTextDocument> {
  const data = new Uint8Array(bytes);
  let parser: Awaited<ReturnType<typeof initKf8File>> | Awaited<ReturnType<typeof initMobiFile>>;

  try {
    parser = await initKf8File(data);
  } catch {
    parser = await initMobiFile(data);
  }

  try {
    const metadata = parser.getMetadata();
    const title = metadata.title || fallbackTitle;
    const spine = parser.getSpine();
    const allBlobUrls = new Set<string>();
    const retainedBlobUrls = new Set<string>();

    const chapters = spine.map((item, index) => {
      const chapter = parser.loadChapter(item.id);
      if (chapter?.html) {
        for (const url of extractBlobUrls(chapter.html)) {
          allBlobUrls.add(url);
        }
      }
      if (Array.isArray(chapter?.css)) {
        for (const cssPart of chapter.css) {
          if (cssPart?.href) {
            for (const url of extractBlobUrls(cssPart.href)) {
              allBlobUrls.add(url);
            }
          }
        }
      }

      const html = chapter?.html ? cleanHtml(chapter.html) : "<p></p>";
      for (const url of extractBlobUrls(html)) {
        retainedBlobUrls.add(url);
      }

      return {
        id: item.id || `mobi-${index + 1}`,
        title: `Chapter ${index + 1}`,
        html,
        plainText: html.replace(/<[^>]+>/g, " ")
      };
    });

    const toc = flattenToc(parser.getToc() as Array<{ label: string; href: string; children?: unknown[] }>);

    for (const url of allBlobUrls) {
      if (!retainedBlobUrls.has(url)) {
        URL.revokeObjectURL(url);
      }
    }

    return {
      kind: "text",
      title,
      author: Array.isArray(metadata.author) ? metadata.author.join(", ") : undefined,
      objectUrls: [...retainedBlobUrls],
      chapters: chapters.length
        ? chapters
        : [
            {
              id: "mobi-empty",
              title,
              html: "<p></p>",
              plainText: ""
            }
          ],
      toc: toc.length ? toc : chapters.map((chapter) => ({ id: chapter.id, label: chapter.title }))
    };
  } catch (error) {
    parser.destroy();
    throw error;
  }
}
