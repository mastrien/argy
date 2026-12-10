import { describe, expect, it } from "vitest";
import { describeDesktopCommandError } from "./describeDesktopCommandError";

describe("describeDesktopCommandError", () => {
  it.each([
    [{ code: "IO_ERROR", message: "arquivo em uso" }, "arquivo em uso"],
    [new Error("falhou"), "falhou"],
    ["texto puro", "texto puro"],
    [{ code: "IO_ERROR" }, "padrão"],
    [{ message: 42 }, "padrão"],
    [null, "padrão"],
    ["", "padrão"],
  ])("describes %o", (error, expected) => {
    expect(describeDesktopCommandError(error, "padrão")).toBe(expected);
  });
});
