import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { ChoiceList } from "./SettingsControls";

describe("ChoiceList", () => {
  it("renders role=group with aria-label and sets aria-pressed on each option", () => {
    const html = renderToStaticMarkup(
      <ChoiceList
        ariaLabel="Source type"
        value="json"
        options={[
          ["url", "URL"],
          ["json", "JSON"],
          ["html", "HTML"]
        ]}
        onChange={() => undefined}
      />
    );

    expect(html).toContain('role="group"');
    expect(html).toContain('aria-label="Source type"');
    expect(html).toContain('aria-pressed="false">URL</button>');
    expect(html).toContain('class="active" type="button" aria-pressed="true">JSON</button>');
    expect(html).toContain('aria-pressed="false">HTML</button>');
  });
});
