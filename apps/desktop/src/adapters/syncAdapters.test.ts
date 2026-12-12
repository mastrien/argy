import { describe, expect, it, vi } from "vitest";

const invokeMock = vi.fn();
const listenMock = vi.fn();

vi.mock("@tauri-apps/api/event", () => ({
  listen: (...args: unknown[]) => listenMock(...args),
}));

vi.mock("@tauri-apps/api/core", () => ({
  invoke: (...args: unknown[]) => invokeMock(...args),
}));

import { TauriSyncAdapter } from "./syncAdapters";

describe("TauriSyncAdapter", () => {
  it("calls the commands the backend registers", async () => {
    invokeMock.mockResolvedValue({ isEnabled: false, port: null, pairing: null });
    const port = new TauriSyncAdapter();

    await port.getStatus();
    await port.setEnabled(true);
    await port.resetPairing();

    expect(invokeMock.mock.calls).toEqual([
      ["get_sync_status"],
      ["set_sync_enabled", { isEnabled: true }],
      ["reset_sync_pairing"],
    ]);
  });

  it("listens for changes from the phone until it stops", async () => {
    const unlisten = vi.fn();
    listenMock.mockResolvedValue(unlisten);
    const listener = vi.fn();

    const stop = new TauriSyncAdapter().onLibraryChanged(listener);
    const [event, handler] = listenMock.mock.calls[0] as [string, () => void];
    handler();
    stop();
    await Promise.resolve();

    expect(event).toBe("sync-applied");
    expect(listener).toHaveBeenCalledTimes(1);
    expect(unlisten).toHaveBeenCalledTimes(1);
  });
});
