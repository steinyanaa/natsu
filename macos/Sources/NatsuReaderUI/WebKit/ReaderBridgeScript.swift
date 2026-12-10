import Foundation
import NatsuCore

/// Generates the native WKWebView HTML shell, Natsu reader CSS (including vertical-rl, ruby,
/// paged CSS columns, and manga EPUB single/double/webtoon/cover-solo/RTL/scroll-snap rules),
/// and the `WKScriptMessageHandler` JavaScript bridge enforcing `lazyRadius = 2` and image
/// prefetching at `lazyRadius + 2`.
public enum ReaderBridgeScript {
    public static let messageHandlerName = "natsuReader"

    public static func hostHTML(
        document: ParsedTextDocument,
        preferences: ReaderPreferences,
        isMangaEpub: Bool
    ) -> String {
        let effectiveMode = MangaEpubLayoutEngine.effectiveReaderMode(
            isMangaEpub: isMangaEpub,
            preferred: preferences.readerMode
        )
        let readingFocus = MangaEpubLayoutEngine.effectiveReadingFocus(
            isMangaEpub: isMangaEpub,
            preferred: preferences.readingFocus
        )
        let mangaLayout: ComicLayout = isMangaEpub ? preferences.comicLayout : .single
        let mangaRtl = isMangaEpub && preferences.readingDirection == .rtl
        let mangaCoverSolo = isMangaEpub && preferences.comicCoverSolo
        let isEpub = document.format == .epub

        let spreads = MangaEpubLayoutEngine.computeChapterSpreads(
            layouts: document.chapters.map(\.layout),
            layout: mangaLayout,
            coverSolo: mangaCoverSolo
        )

        let readerClasses = buildReaderClasses(
            isEpub: isEpub,
            effectiveMode: effectiveMode,
            preferences: preferences,
            readingFocus: readingFocus,
            isMangaEpub: isMangaEpub,
            mangaLayout: mangaLayout,
            mangaRtl: mangaRtl
        )

        let sectionsHTML = buildSectionsHTML(
            document: document,
            isEpub: isEpub,
            spreads: spreads,
            preferences: preferences,
            mangaRtl: mangaRtl
        )

        let titleHeader = !isEpub
            ? "<h1>\(escapeHtml(document.title))</h1>" +
              (document.author.map { "<p class=\"reader-author\">\(escapeHtml($0))</p>" } ?? "")
            : ""

        return """
        <!doctype html>
        <html>
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1" />
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src natsu-book: data:; font-src natsu-book: data:; style-src 'unsafe-inline' natsu-book:; script-src 'unsafe-inline';" />
          <style>
          \(readerCSS)
          </style>
        </head>
        <body data-preset="\(preferences.readerColorPreset.rawValue)">
          <div id="natsu-scroller" class="\(readerClasses)"
               style="--reader-font-size: \(preferences.fontSize)px; --reader-line-height: \(preferences.lineHeight); --reader-column-width: \(preferences.columnWidth)px; --reader-font-family: \(escapeHtml(preferences.fontFamily));">
            <article id="natsu-document" class="text-document">
              \(titleHeader)
              \(sectionsHTML)
            </article>
          </div>
          <script>
          \(bridgeJavaScript(isEpub: isEpub, chapterCount: document.chapters.count))
          </script>
        </body>
        </html>
        """
    }

    private static func buildReaderClasses(
        isEpub: Bool,
        effectiveMode: ReaderMode,
        preferences: ReaderPreferences,
        readingFocus: Bool,
        isMangaEpub: Bool,
        mangaLayout: ComicLayout,
        mangaRtl: Bool
    ) -> String {
        var classes = ["text-reader", effectiveMode.rawValue]
        if isEpub { classes.append("epub-text-reader") }
        if preferences.justify {
            classes.append("justify")
            classes.append("justify-align")
            if preferences.hyphenate { classes.append("hyphenate") }
        } else {
            classes.append("auto-align")
        }
        if readingFocus { classes.append("reading-focus-active") }
        if isMangaEpub {
            classes.append("manga-epub")
            classes.append("manga-layout-\(mangaLayout.rawValue)")
            if !preferences.mangaSnapToPage { classes.append("manga-no-snap") }
            if mangaRtl { classes.append("manga-rtl") }
        }
        if preferences.reduceMotion { classes.append("reduce-motion") }
        return classes.joined(separator: " ")
    }

    private static func buildSectionsHTML(
        document: ParsedTextDocument,
        isEpub: Bool,
        spreads: [[Int]],
        preferences: ReaderPreferences,
        mangaRtl: Bool
    ) -> String {
        let initialMounted = MangaEpubLayoutEngine.mountedChapterIndices(
            isEpub: isEpub,
            activeChapterIndex: 0,
            totalChapters: document.chapters.count,
            spreads: spreads,
            lazyRadius: MangaEpubLayoutEngine.defaultLazyRadius
        )

        func renderChapter(_ idx: Int) -> String {
            let chapter = document.chapters[idx]
            let shouldRender = initialMounted.contains(idx)
            let estHeight = Int(MangaEpubLayoutEngine.estimateChapterHeight(
                chapter: chapter,
                preferences: preferences,
                viewportHeight: 900
            ))

            var sectionClasses = ["text-chapter"]
            if preferences.dropCap && isEpub { sectionClasses.append("drop-cap-active") }
            if isEpub && !shouldRender { sectionClasses.append("lazy-chapter-placeholder") }
            if isEpub && chapter.layout == .fixed { sectionClasses.append("epub-fixed-chapter") }
            if isEpub && chapter.layout == .vertical { sectionClasses.append("epub-vertical-chapter") }

            var styleParts = ["--lazy-chapter-height: \(estHeight)px"]
            if let vp = chapter.viewport {
                styleParts.append("--epub-page-width: \(vp.width)")
                styleParts.append("--epub-page-height: \(vp.height)")
            }

            let inner: String
            if !shouldRender {
                inner = #"<div class="chapter-lazy-shell" aria-label="\#(escapeHtml(chapter.title))"></div>"#
            } else {
                let heading = (!isEpub && document.chapters.count > 1) ? "<h2>\(escapeHtml(chapter.title))</h2>" : ""
                inner = "\(heading)\(chapter.html)"
            }

            return """
            <section id="\(escapeHtml(chapter.id))" data-chapter-index="\(idx)" data-rendered="\(shouldRender ? "true" : "false")" class="\(sectionClasses.joined(separator: " "))" style="\(styleParts.joined(separator: "; "))">\(inner)</section>
            """
        }

        return spreads.map { pair in
            if pair.count == 2 {
                let rtlClass = mangaRtl ? " rtl" : ""
                return #"<div class="epub-spread\#(rtlClass)" data-spread="\#(pair[0])-\#(pair[1])">\#(renderChapter(pair[0]))\#(renderChapter(pair[1]))</div>"#
            }
            return renderChapter(pair[0])
        }.joined(separator: "\n")
    }

    private static func escapeHtml(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    public static let readerCSS: String = """
    :root {
      --reader-paper: #ffffff;
      --reader-ink: #1b1b1f;
      --reader-accent: #007aff;
    }
    body[data-preset="paper"] { --reader-paper: #fbf7ef; --reader-ink: #2b241b; }
    body[data-preset="quiet"] { --reader-paper: #f2f4f7; --reader-ink: #24292f; }
    body[data-preset="gray"]  { --reader-paper: #2c2d30; --reader-ink: #e5e7eb; }
    body[data-preset="night"] { --reader-paper: #121316; --reader-ink: #dcdfe4; }

    html, body {
      margin: 0;
      padding: 0;
      width: 100%;
      height: 100%;
      overflow: hidden;
      background: var(--reader-paper);
      color: var(--reader-ink);
      -webkit-font-smoothing: antialiased;
      text-rendering: optimizeLegibility;
    }

    .text-reader {
      position: relative;
      width: 100%;
      height: 100%;
      overflow-y: auto;
      overflow-x: hidden;
      box-sizing: border-box;
      padding: 40px 24px 80px;
    }

    .text-document {
      margin: 0 auto;
      max-width: var(--reader-column-width, 720px);
      font-family: var(--reader-font-family, serif);
      font-size: var(--reader-font-size, 18px);
      line-height: var(--reader-line-height, 1.75);
      overflow-wrap: break-word;
    }

    .text-reader.paged {
      overflow-x: auto;
      overflow-y: hidden;
    }
    .text-reader.paged .text-document {
      width: auto;
      max-width: none;
      height: calc(100vh - 96px);
      column-width: var(--reader-column-width, 720px);
      column-gap: 58px;
      column-fill: auto;
    }
    .text-reader.paged .text-chapter {
      scroll-snap-align: start;
      break-before: column;
    }
    .text-reader.paged .text-document img,
    .text-reader.paged .text-document figure,
    .text-reader.paged .text-document blockquote,
    .text-reader.paged .text-document table {
      break-inside: avoid;
    }

    .text-reader.justify .text-document p {
      text-align: justify;
      text-justify: inter-character;
    }
    .text-reader.hyphenate .text-document p {
      hyphens: auto;
      -webkit-hyphens: auto;
    }

    /* CJK vertical-rl and ruby furigana support */
    ruby { ruby-align: center; }
    rt { font-size: 0.55em; line-height: 1; }
    .text-reader.epub-text-reader .text-chapter.epub-vertical-chapter .epub-chapter-body,
    .text-reader.epub-text-reader .epub-chapter-body.vrtl {
      writing-mode: vertical-rl;
      -webkit-writing-mode: vertical-rl;
      text-orientation: mixed;
      overflow-x: auto;
      overflow-y: hidden;
      max-height: calc(100vh - 96px);
    }

    /* Lazy chapter placeholder */
    .text-reader.epub-text-reader .text-chapter.lazy-chapter-placeholder {
      min-height: var(--lazy-chapter-height, 960px);
      display: grid;
      place-items: center;
    }
    .chapter-lazy-shell {
      width: min(82%, var(--reader-column-width, 720px));
      height: min(72px, 12vh);
      border-radius: 999px;
      background: color-mix(in srgb, var(--reader-ink) 6%, transparent);
    }

    /* Fixed-layout EPUB & Manga EPUB (docs/EPUB_MANGA_READING.md) */
    .text-reader.epub-text-reader .text-chapter.epub-fixed-chapter {
      --epub-page-ratio: calc(var(--epub-page-width, 768) / var(--epub-page-height, 1024));
      position: relative;
      width: min(100%, calc((100vh - 96px) * var(--epub-page-ratio)));
      max-width: min(100%, calc(var(--epub-page-width, 768) * 1px));
      min-height: auto;
      aspect-ratio: var(--epub-page-width, 768) / var(--epub-page-height, 1024);
      margin: 0 auto 32px;
      overflow: hidden;
      background: var(--reader-paper);
    }
    .text-reader.epub-text-reader .text-chapter.epub-fixed-chapter img,
    .text-reader.epub-text-reader .text-chapter.epub-fixed-chapter svg {
      display: block;
      width: 100%;
      height: 100%;
      object-fit: contain;
    }

    .text-reader.manga-epub .text-document { max-width: none; }
    .text-reader.manga-epub.manga-layout-single,
    .text-reader.manga-epub.manga-layout-webtoon,
    .text-reader.manga-epub.manga-layout-double {
      scroll-snap-type: y mandatory;
    }
    .text-reader.manga-epub.manga-no-snap {
      scroll-snap-type: none !important;
    }
    .text-reader.manga-epub.manga-no-snap .epub-fixed-chapter,
    .text-reader.manga-epub.manga-no-snap .epub-spread {
      scroll-snap-align: unset !important;
      scroll-snap-stop: unset !important;
    }
    .text-reader.manga-epub.manga-layout-single .epub-fixed-chapter,
    .text-reader.manga-epub.manga-layout-webtoon .epub-fixed-chapter {
      scroll-snap-align: start;
      scroll-snap-stop: always;
      margin-bottom: 0;
    }

    /* Webtoon: seamless full-width with zero chapter gaps or baseline whitespace */
    .text-reader.manga-epub.manga-layout-webtoon .epub-fixed-chapter {
      width: 100% !important;
      max-width: none !important;
      min-height: 0 !important;
      margin: 0 !important;
      padding: 0 !important;
      box-shadow: none;
    }
    .text-reader.manga-epub.manga-layout-webtoon .text-chapter + .text-chapter {
      margin-top: 0;
      padding-top: 0;
      border-top: none;
    }
    .text-reader.manga-epub.manga-layout-webtoon .epub-chapter-body { line-height: 0; }
    .text-reader.manga-epub.manga-layout-webtoon .epub-chapter-body > img { display: block; }

    /* Double-page spread with RTL support */
    .epub-spread {
      display: flex;
      flex-direction: row;
      justify-content: center;
      align-items: stretch;
      gap: 4px;
      height: calc(100vh - 96px);
      scroll-snap-align: start;
      scroll-snap-stop: always;
    }
    .epub-spread.rtl { flex-direction: row-reverse; }
    .epub-spread .epub-fixed-chapter {
      height: 100% !important;
      width: auto !important;
      max-width: calc(50% - 2px) !important;
      margin: 0 !important;
      flex: 0 1 auto;
    }

    /* Highlights */
    mark.natsu-highlight { border-radius: 3px; padding: 0 1px; }
    mark.natsu-highlight[data-color="yellow"] { background: rgba(255, 214, 10, 0.38); }
    mark.natsu-highlight[data-color="green"]  { background: rgba(52, 199, 89, 0.32); }
    mark.natsu-highlight[data-color="blue"]   { background: rgba(10, 132, 255, 0.28); }
    mark.natsu-highlight[data-color="pink"]   { background: rgba(255, 55, 95, 0.28); }
    """

    public static func bridgeJavaScript(isEpub: Bool, chapterCount: Int) -> String {
        """
        (function() {
          const IS_EPUB = \(isEpub ? "true" : "false");
          const CHAPTER_COUNT = \(chapterCount);
          const LAZY_RADIUS = 2;
          const PREFETCH_RADIUS = LAZY_RADIUS + 2;

          const scroller = document.getElementById("natsu-scroller");
          const docRoot = document.getElementById("natsu-document");
          const preloadedImages = new Map();
          let activeChapterIndex = 0;
          let progressRaf = null;
          let hoverTimer = null;

          function postMessage(type, payload) {
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(messageHandlerName)) {
              window.webkit.messageHandlers.\(messageHandlerName).postMessage({ type: type, payload: payload || {} });
            }
          }

          function isPaged() {
            return scroller.classList.contains("paged");
          }

          function extractNoteHtml(targetId) {
            const el = document.getElementById(targetId);
            if (!el) return null;
            const inlineTags = new Set(["A", "SPAN", "SUP", "SUB", "B", "I", "EM", "STRONG", "SMALL"]);
            let node = el;
            if (inlineTags.has(node.tagName) || (node.textContent || "").trim().length < 4) {
              const block = node.closest("p, li, dd, aside, section, blockquote, td, div");
              if (block && block !== node) node = block;
            }
            return node.innerHTML;
          }

          function syncLazyWindow(centerIndex) {
            if (!IS_EPUB) return;
            const sections = docRoot.querySelectorAll("section.text-chapter");
            const desiredMount = new Set();

            const spreads = docRoot.querySelectorAll(".epub-spread");
            const spreadGroups = new Map();
            spreads.forEach((sp) => {
              const indices = [...sp.querySelectorAll("section.text-chapter")].map((s) => Number(s.dataset.chapterIndex));
              indices.forEach((i) => spreadGroups.set(i, indices));
            });

            for (let i = 0; i < sections.length; i++) {
              if (Math.abs(i - centerIndex) <= LAZY_RADIUS) {
                const group = spreadGroups.get(i) || [i];
                group.forEach((g) => desiredMount.add(g));
              }
            }

            sections.forEach((sec) => {
              const idx = Number(sec.dataset.chapterIndex);
              const rendered = sec.dataset.rendered === "true";
              if (desiredMount.has(idx) && !rendered) {
                postMessage("requestChapter", { chapterIndex: idx });
              } else if (!desiredMount.has(idx) && rendered) {
                const measured = Math.max(480, Math.ceil(sec.getBoundingClientRect().height));
                sec.style.setProperty("--lazy-chapter-height", measured + "px");
                sec.dataset.rendered = "false";
                sec.classList.add("lazy-chapter-placeholder");
                sec.innerHTML = '<div class="chapter-lazy-shell"></div>';
              }
            });

            // Image prefetch window: lazyRadius + 2
            const prefStart = Math.max(0, centerIndex - PREFETCH_RADIUS);
            const prefEnd = Math.min(CHAPTER_COUNT - 1, centerIndex + PREFETCH_RADIUS);
            postMessage("prefetchWindow", { start: prefStart, end: prefEnd });
          }

          function readScrollAnchor() {
            const paged = isPaged();
            const max = paged
              ? scroller.scrollWidth - scroller.clientWidth
              : scroller.scrollHeight - scroller.clientHeight;
            const current = paged ? scroller.scrollLeft : scroller.scrollTop;
            const scrollerRect = scroller.getBoundingClientRect();
            const sections = [...docRoot.querySelectorAll("section.text-chapter")];
            let closest = null;
            let bestDist = Infinity;

            for (const sec of sections) {
              const rect = sec.getBoundingClientRect();
              const dist = Math.abs(paged ? rect.left - scrollerRect.left : rect.top - scrollerRect.top);
              if (dist < bestDist) {
                bestDist = dist;
                closest = sec;
              }
            }

            const chapterOffset = closest
              ? Math.max(0, current - (paged ? closest.offsetLeft : closest.offsetTop))
              : 0;
            const nextIndex = closest ? Number(closest.dataset.chapterIndex) : 0;

            return {
              chapterId: closest ? closest.id : null,
              chapterOffset: chapterOffset,
              activeChapterIndex: nextIndex,
              current: current,
              total: Math.max(0, max),
              percent: max <= 0 ? 0 : Math.max(0, Math.min(1, current / max))
            };
          }

          function emitProgress() {
            const anchor = readScrollAnchor();
            if (anchor.activeChapterIndex !== activeChapterIndex) {
              activeChapterIndex = anchor.activeChapterIndex;
              syncLazyWindow(activeChapterIndex);
            }
            postMessage("progress", anchor);
          }

          scroller.addEventListener("scroll", () => {
            if (progressRaf !== null) return;
            progressRaf = requestAnimationFrame(() => {
              progressRaf = null;
              emitProgress();
            });
          }, { passive: true });

          docRoot.addEventListener("click", (event) => {
            const anchor = event.target && event.target.closest ? event.target.closest("a[href]") : null;
            if (!anchor) return;
            const href = (anchor.getAttribute("href") || "").trim();
            if (!href) return;

            if (IS_EPUB && anchor.dataset.epubNoteRef === "true") {
              event.preventDefault();
              clearTimeout(hoverTimer);
              const targetId = anchor.dataset.epubNoteTargetId || (href.startsWith("#") ? href.slice(1) : "");
              if (targetId) {
                if (!anchor.id) anchor.id = "natsu-ref-" + targetId;
                postMessage("noteClick", {
                  targetId: targetId,
                  label: (anchor.textContent || "").trim(),
                  refId: anchor.id,
                  html: extractNoteHtml(targetId)
                });
              }
              return;
            }

            if (href.startsWith("#")) {
              event.preventDefault();
              window.natsuBridge.scrollToTarget(href.slice(1));
              return;
            }

            if (/^(?:https?:|\\/\\/)/i.test(href)) {
              event.preventDefault();
              postMessage("externalLink", { href: href });
              return;
            }

            event.preventDefault();
          }, true);

          if (IS_EPUB) {
            docRoot.addEventListener("mouseover", (event) => {
              const anchor = event.target && event.target.closest ? event.target.closest("[data-epub-note-ref='true']") : null;
              if (!anchor) return;
              const targetId = anchor.dataset.epubNoteTargetId;
              if (!targetId) return;
              clearTimeout(hoverTimer);
              hoverTimer = setTimeout(() => {
                const rect = anchor.getBoundingClientRect();
                postMessage("noteHover", {
                  targetId: targetId,
                  html: extractNoteHtml(targetId),
                  rect: { left: rect.left, top: rect.top, width: rect.width, height: rect.height }
                });
              }, 120);
            });

            docRoot.addEventListener("mouseout", (event) => {
              if (!event.target || !event.target.closest || !event.target.closest("[data-epub-note-ref='true']")) return;
              clearTimeout(hoverTimer);
              postMessage("noteHoverEnd", {});
            });
          }

          document.addEventListener("mouseup", () => {
            const sel = window.getSelection();
            if (!sel || sel.isCollapsed) return;
            const text = sel.toString().trim();
            if (!text) return;
            const range = sel.getRangeAt(0);
            const rect = range.getBoundingClientRect();
            const chapterEl = range.startContainer.parentElement
              ? range.startContainer.parentElement.closest("section.text-chapter")
              : null;
            postMessage("selection", {
              text: text,
              chapterId: chapterEl ? chapterEl.id : "",
              rect: { left: rect.left, top: rect.top, width: rect.width, height: rect.height }
            });
          });

          window.natsuBridge = {
            mountChapter: function(index, html) {
              const sec = docRoot.querySelector('section.text-chapter[data-chapter-index="' + index + '"]');
              if (!sec) return;
              sec.innerHTML = html;
              sec.dataset.rendered = "true";
              sec.classList.remove("lazy-chapter-placeholder");
            },
            prefetchImageUrls: function(urls) {
              const keep = new Set(urls || []);
              for (const url of keep) {
                if (preloadedImages.has(url)) continue;
                const img = new Image();
                img.decoding = "async";
                img.loading = "eager";
                img.src = url;
                preloadedImages.set(url, img);
              }
              for (const [url, img] of preloadedImages.entries()) {
                if (!keep.has(url)) {
                  img.src = "";
                  preloadedImages.delete(url);
                }
              }
            },
            scrollToTarget: function(targetId) {
              const target = document.getElementById(targetId);
              if (!target) return false;
              const scrollerRect = scroller.getBoundingClientRect();
              const targetRect = target.getBoundingClientRect();
              if (isPaged()) {
                scroller.scrollLeft = Math.max(0, scroller.scrollLeft + (targetRect.left - scrollerRect.left) - 28);
              } else {
                scroller.scrollTop = Math.max(0, scroller.scrollTop + (targetRect.top - scrollerRect.top) - 28);
              }
              emitProgress();
              return true;
            },
            restoreAnchor: function(chapterId, chapterOffset, percent) {
              const target = chapterId ? document.getElementById(chapterId) : null;
              if (target) {
                if (isPaged()) {
                  scroller.scrollLeft = target.offsetLeft + (chapterOffset || 0);
                } else {
                  scroller.scrollTop = target.offsetTop + (chapterOffset || 0);
                }
              } else if (isPaged()) {
                scroller.scrollLeft = (percent || 0) * Math.max(0, scroller.scrollWidth - scroller.clientWidth);
              } else {
                scroller.scrollTop = (percent || 0) * Math.max(0, scroller.scrollHeight - scroller.clientHeight);
              }
              emitProgress();
            },
            nudgePage: function(direction) {
              if (isPaged()) {
                scroller.scrollLeft += direction * scroller.clientWidth;
              } else {
                scroller.scrollTop += direction * Math.round(scroller.clientHeight * 0.9);
              }
              emitProgress();
            }
          };

          syncLazyWindow(0);
        })();
        """
    }
}
