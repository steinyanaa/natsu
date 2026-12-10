import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { createTranslator } from "../i18n";
import { SelectionMenu } from "./SelectionMenu";

describe("SelectionMenu accessibility labels", () => {
  it.each(["zh-CN", "ja-JP", "en-US"] as const)(
    "renders valid localized labels for %s with zero corrupted question-mark strings",
    (locale) => {
      const t = createTranslator(locale);
      const html = renderToStaticMarkup(
        <SelectionMenu
          x={100}
          y={120}
          t={t}
          selectedText="hello"
          onHighlight={() => undefined}
          onCopy={() => undefined}
          onNote={() => undefined}
          onLookup={() => undefined}
        />
      );

      expect(html).not.toContain("????");
      expect(html).not.toContain('title="??"');
      expect(html).toContain(`aria-label="${t("selectionMenu")}"`);
      expect(html).toContain(`aria-label="${t("copySelection")}"`);
      expect(html).toContain(`aria-label="${t("highlightYellow")}"`);
      expect(html).toContain(`aria-label="${t("addNote")}"`);
      expect(html).toContain(`aria-label="${t("lookupDictionary")}"`);
    }
  );
});
