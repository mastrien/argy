import { act, renderHook, waitFor } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryDesktopUpdaterAdapter } from "@/adapters/inMemoryDesktopUpdaterAdapter";
import { useDesktopAppUpdater } from "./useDesktopAppUpdater";

describe("useDesktopAppUpdater", () => {
  it("silently checks on startup, transitions to available, and installs update to ready-to-restart", async () => {
    const adapter = new InMemoryDesktopUpdaterAdapter({
      availableUpdate: {
        currentVersion: "0.1.0",
        availableVersion: "0.3.0",
        releaseNotes: "Lançamento desktop.",
        publishedAt: "2026-11-28T20:00:00Z",
      },
    });

    const { result } = renderHook(() =>
      useDesktopAppUpdater({ updaterPort: adapter }),
    );

    await waitFor(() => {
      expect(result.current.state.phase).toBe("available");
    });
    expect(result.current.state.updateInfo?.availableVersion).toBe("0.3.0");

    await act(async () => {
      await result.current.installAvailableUpdate();
    });
    expect(result.current.state.phase).toBe("ready-to-restart");

    await act(async () => {
      await result.current.relaunchApp();
    });
    expect(adapter.relaunchCalls).toBe(1);
  });

  it("shows up-to-date on manual check when none available and error when manual check fails", async () => {
    const upToDateAdapter = new InMemoryDesktopUpdaterAdapter();
    const { result } = renderHook(() =>
      useDesktopAppUpdater({
        updaterPort: upToDateAdapter,
        autoCheckOnMount: false,
      }),
    );

    await act(async () => {
      await result.current.checkForUpdatesManual();
    });
    expect(result.current.state.phase).toBe("up-to-date");

    const failingAdapter = new InMemoryDesktopUpdaterAdapter({
      checkError: new Error("Sem conexão"),
    });
    const { result: failHook } = renderHook(() =>
      useDesktopAppUpdater({
        updaterPort: failingAdapter,
        autoCheckOnMount: false,
      }),
    );

    await act(async () => {
      await failHook.current.checkForUpdatesManual();
    });
    expect(failHook.current.state.phase).toBe("error");
    expect(failHook.current.state.errorMessage).toBe("Sem conexão");
  });
});
