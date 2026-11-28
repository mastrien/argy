import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { createInitialDesktopUpdateState } from "@/domain/desktopUpdateModel";
import { DesktopUpdateNotificationBanner } from "./DesktopUpdateNotificationBanner";

const BASE = createInitialDesktopUpdateState();
const SAMPLE_INFO = {
  currentVersion: "0.1.0",
  availableVersion: "0.2.0",
  releaseNotes: "Melhorias no player.",
  publishedAt: "2026-11-28T20:00:00Z",
};

describe("DesktopUpdateNotificationBanner", () => {
  it("renders nothing when idle or startup up-to-date", () => {
    const { container, rerender } = render(
      <DesktopUpdateNotificationBanner
        onDismiss={vi.fn()}
        onInstallUpdate={vi.fn()}
        onRelaunchApp={vi.fn()}
        onRetryCheck={vi.fn()}
        state={BASE}
      />,
    );
    expect(container.firstChild).toBeNull();

    rerender(
      <DesktopUpdateNotificationBanner
        onDismiss={vi.fn()}
        onInstallUpdate={vi.fn()}
        onRelaunchApp={vi.fn()}
        onRetryCheck={vi.fn()}
        state={{ ...BASE, phase: "up-to-date", checkSource: "startup" }}
      />,
    );
    expect(container.firstChild).toBeNull();
  });

  it("displays available update with Atualizar action button and handles click", () => {
    const onInstallUpdate = vi.fn();
    render(
      <DesktopUpdateNotificationBanner
        onDismiss={vi.fn()}
        onInstallUpdate={onInstallUpdate}
        onRelaunchApp={vi.fn()}
        onRetryCheck={vi.fn()}
        state={{
          ...BASE,
          phase: "available",
          updateInfo: SAMPLE_INFO,
          checkSource: "startup",
        }}
      />,
    );

    expect(
      screen.getByText("Atualização disponível para o Argy Desktop"),
    ).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Atualizar" }));
    expect(onInstallUpdate).toHaveBeenCalledTimes(1);
  });

  it("displays progress during download and relaunch CTA when ready", () => {
    const onRelaunchApp = vi.fn();
    const { rerender } = render(
      <DesktopUpdateNotificationBanner
        onDismiss={vi.fn()}
        onInstallUpdate={vi.fn()}
        onRelaunchApp={onRelaunchApp}
        onRetryCheck={vi.fn()}
        state={{
          ...BASE,
          phase: "downloading",
          updateInfo: SAMPLE_INFO,
          downloadedBytes: 60,
          totalBytes: 100,
        }}
      />,
    );
    expect(screen.getByText(/Baixando atualização v0\.2\.0 \(60%\)/)).toBeInTheDocument();

    rerender(
      <DesktopUpdateNotificationBanner
        onDismiss={vi.fn()}
        onInstallUpdate={vi.fn()}
        onRelaunchApp={onRelaunchApp}
        onRetryCheck={vi.fn()}
        state={{
          ...BASE,
          phase: "ready-to-restart",
          updateInfo: SAMPLE_INFO,
        }}
      />,
    );
    fireEvent.click(
      screen.getByRole("button", { name: "Reiniciar para concluir" }),
    );
    expect(onRelaunchApp).toHaveBeenCalledTimes(1);
  });
});
