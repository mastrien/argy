import { describe, expect, it, vi } from "vitest";
import { InMemoryDesktopUpdaterAdapter } from "./inMemoryDesktopUpdaterAdapter";

describe("InMemoryDesktopUpdaterAdapter", () => {
  it("reports available update, streams byte progress, and tracks relaunch", async () => {
    const adapter = new InMemoryDesktopUpdaterAdapter({
      availableUpdate: {
        currentVersion: "0.1.0",
        availableVersion: "0.2.0",
        releaseNotes: "Novo player local e melhorias.",
        publishedAt: "2026-11-28T20:00:00Z",
      },
    });
    const onProgress = vi.fn();

    const found = await adapter.checkForAppUpdate();
    expect(found?.availableVersion).toBe("0.2.0");

    await adapter.downloadAndInstallAppUpdate(onProgress);
    expect(onProgress.mock.calls).toEqual([
      [0, 100],
      [50, 100],
      [100, 100],
    ]);

    await adapter.relaunchDesktopApp();
    expect(adapter.checkCalls).toBe(1);
    expect(adapter.installCalls).toBe(1);
    expect(adapter.relaunchCalls).toBe(1);
  });

  it("throws when trying to install without available update", async () => {
    const adapter = new InMemoryDesktopUpdaterAdapter();
    expect(await adapter.checkForAppUpdate()).toBeNull();
    await expect(adapter.downloadAndInstallAppUpdate()).rejects.toThrow(
      /Nenhuma atualização disponível/i,
    );
  });
});
