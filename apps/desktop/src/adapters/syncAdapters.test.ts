import { describe, expect, it, vi } from "vitest";

const invokeMock = vi.fn();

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
});
