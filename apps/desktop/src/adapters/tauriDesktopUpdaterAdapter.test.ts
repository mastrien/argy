import { beforeEach, describe, expect, it, vi } from "vitest";

const checkMock = vi.fn();
const relaunchMock = vi.fn();

vi.mock("@tauri-apps/plugin-updater", () => ({
  check: () => checkMock(),
}));

vi.mock("@tauri-apps/plugin-process", () => ({
  relaunch: () => relaunchMock(),
}));

import { TauriDesktopUpdaterAdapter } from "./tauriDesktopUpdaterAdapter";

describe("TauriDesktopUpdaterAdapter", () => {
  beforeEach(() => {
    checkMock.mockReset();
    relaunchMock.mockReset();
  });

  it("coalesces concurrent checks and closes superseded Update handles", async () => {
    const closeFirst = vi.fn().mockResolvedValue(undefined);
    const firstHandle = {
      currentVersion: "0.1.0",
      version: "0.2.0",
      body: "Notas v0.2.0",
      date: "2026-11-28T20:00:00Z",
      close: closeFirst,
      downloadAndInstall: vi.fn(),
    };
    const secondHandle = {
      currentVersion: "0.1.0",
      version: "0.3.0",
      body: undefined,
      date: undefined,
      close: vi.fn(),
      downloadAndInstall: vi.fn(),
    };

    checkMock.mockResolvedValueOnce(firstHandle).mockResolvedValueOnce(secondHandle);

    const adapter = new TauriDesktopUpdaterAdapter();
    const [resA, resB] = await Promise.all([
      adapter.checkForAppUpdate(),
      adapter.checkForAppUpdate(),
    ]);

    expect(checkMock).toHaveBeenCalledTimes(1);
    expect(resA?.availableVersion).toBe("0.2.0");
    expect(resB?.availableVersion).toBe("0.2.0");

    const resC = await adapter.checkForAppUpdate();
    expect(closeFirst).toHaveBeenCalledTimes(1);
    expect(resC?.availableVersion).toBe("0.3.0");
  });

  it("streams Started/Progress/Finished download events and relaunches", async () => {
    const downloadAndInstall = vi.fn(
      async (onEvent: (event: unknown) => void) => {
        onEvent({ event: "Started", data: { contentLength: 100 } });
        onEvent({ event: "Progress", data: { chunkLength: 40 } });
        onEvent({ event: "Progress", data: { chunkLength: 60 } });
        onEvent({ event: "Finished" });
      },
    );

    checkMock.mockResolvedValueOnce({
      currentVersion: "0.1.0",
      version: "0.2.0",
      close: vi.fn(),
      downloadAndInstall,
    });
    relaunchMock.mockResolvedValueOnce(undefined);

    const adapter = new TauriDesktopUpdaterAdapter();
    await expect(adapter.downloadAndInstallAppUpdate()).rejects.toThrow(
      /Nenhuma atualização pendente/i,
    );

    await adapter.checkForAppUpdate();
    const progressCalls: Array<[number, number | null]> = [];
    await adapter.downloadAndInstallAppUpdate((downloaded, total) => {
      progressCalls.push([downloaded, total]);
    });

    expect(progressCalls).toEqual([
      [0, 100],
      [40, 100],
      [100, 100],
      [100, 100],
    ]);

    await adapter.relaunchDesktopApp();
    expect(relaunchMock).toHaveBeenCalledTimes(1);
  });
});
