import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

const css = readFileSync(resolve(__dirname, "smoothuiTheme.css"), "utf8").replace(/\r\n/g, "\n");

function colorDeclarations(opening: string): string[] {
  const start = css.indexOf(opening);
  const block = css.slice(start, css.indexOf("\n}\n", start));
  return start < 0 ? [] : (block.match(/^ {2}--color-[\w-]+:[^;]*;/gm) ?? []);
}

describe("smoothuiTheme nested scopes", () => {
  it("re-resolves every theme color inside .light and .dark containers", () => {
    const theme = colorDeclarations("@theme {");

    expect(theme.length).toBeGreaterThan(40);
    expect(colorDeclarations(":where(.light, .dark) {")).toEqual(theme);
  });
});
