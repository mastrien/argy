import { describe, expect, it } from "vitest";
import {
  computeUpdateProgressPercent,
  createInitialDesktopUpdateState,
  isNewerSemanticVersion,
} from "./desktopUpdateModel";

describe("desktopUpdateModel", () => {
  it("computes bounded percentage across null, partial, and overflowing byte counts", () => {
    expect(computeUpdateProgressPercent(0, null)).toBe(0);
    expect(computeUpdateProgressPercent(500, 0)).toBe(0);
    expect(computeUpdateProgressPercent(250, 1000)).toBe(25);
    expect(computeUpdateProgressPercent(1500, 1000)).toBe(100);
  });

  it("compares semantic versions accurately with optional v prefix", () => {
    expect(isNewerSemanticVersion("0.1.0", "0.2.0")).toBe(true);
    expect(isNewerSemanticVersion("v0.1.0", "v0.1.1")).toBe(true);
    expect(isNewerSemanticVersion("1.2.0", "1.2.0")).toBe(false);
    expect(isNewerSemanticVersion("1.2.1", "1.2.0")).toBe(false);
    expect(isNewerSemanticVersion("invalid", "0.2.0")).toBe(false);
  });

  it("initializes idle update state without dismissal", () => {
    const state = createInitialDesktopUpdateState();
    expect(state.phase).toBe("idle");
    expect(state.updateInfo).toBeNull();
    expect(state.isDismissed).toBe(false);
  });
});
