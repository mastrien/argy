import { afterEach, describe, expect, it, vi } from "vitest";

const convertFileSrcMock = vi.fn((filePath: string) => `asset://converted/${filePath}`);

vi.mock("@tauri-apps/api/core", () => ({
  convertFileSrc: (filePath: string) => convertFileSrcMock(filePath),
  invoke: vi.fn(),
}));

import { resolveMediaCoverSrc } from "./tauriDesktopLibraryAdapter";

describe("resolveMediaCoverSrc", () => {
  afterEach(() => {
    delete (window as unknown as Record<string, unknown>).__TAURI_INTERNALS__;
    convertFileSrcMock.mockClear();
  });

  it("returns null for empty values or local paths outside Tauri runtime", () => {
    expect(resolveMediaCoverSrc(null)).toBeNull();
    expect(resolveMediaCoverSrc("   ")).toBeNull();
    expect(resolveMediaCoverSrc("C:/Users/Argy/covers/m1.jpg")).toBeNull();
  });

  it("passes through direct image URLs and converts local cover paths inside Tauri runtime", () => {
    expect(resolveMediaCoverSrc("  data:image/png;base64,AAA  ")).toBe(
      "data:image/png;base64,AAA",
    );
    expect(resolveMediaCoverSrc("asset://localhost/m1.jpg")).toBe(
      "asset://localhost/m1.jpg",
    );

    (window as unknown as Record<string, unknown>).__TAURI_INTERNALS__ = {};
    expect(resolveMediaCoverSrc("C:/Users/Argy/covers/m1.jpg")).toBe(
      "asset://converted/C:/Users/Argy/covers/m1.jpg",
    );
    expect(convertFileSrcMock).toHaveBeenCalledWith(
      "C:/Users/Argy/covers/m1.jpg",
    );
  });
});
