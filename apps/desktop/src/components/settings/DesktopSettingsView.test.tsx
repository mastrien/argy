import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { DesktopSettingsView } from "./DesktopSettingsView";

describe("DesktopSettingsView", () => {
  it("disables bitrate selector when FLAC is chosen and submits valid settings", () => {
    const onSaveSettings = vi.fn();
    render(
      <DesktopSettingsView
        onSaveSettings={onSaveSettings}
        settings={{
          outputDirectory: "C:/Argy/Audio",
          defaultAudioFormat: "mp3",
          defaultBitrateKbps: 320,
        }}
      />,
    );

    const bitrateSelect = screen.getByLabelText("Bitrate padrão (kbps)");
    expect(bitrateSelect).toBeEnabled();

    fireEvent.change(screen.getByLabelText("Formato padrão de extração"), {
      target: { value: "flac" },
    });
    expect(bitrateSelect).toBeDisabled();

    fireEvent.change(
      screen.getByLabelText("Pasta padrão de saída dos áudios"),
      { target: { value: "  D:/ArgyAudio  " } },
    );
    fireEvent.click(
      screen.getByRole("button", { name: "Salvar configurações" }),
    );

    expect(onSaveSettings).toHaveBeenCalledWith({
      outputDirectory: "D:/ArgyAudio",
      defaultAudioFormat: "flac",
      defaultBitrateKbps: 320,
      accentColor: "pink",
    });
  });

  it("allows picking an accent color option and submits it with settings", () => {
    const onSaveSettings = vi.fn();
    render(
      <DesktopSettingsView
        onSaveSettings={onSaveSettings}
        settings={{
          outputDirectory: "C:/Argy/Audio",
          defaultAudioFormat: "mp3",
          defaultBitrateKbps: 320,
          accentColor: "pink",
        }}
      />,
    );

    const greenBtn = screen.getByRole("button", {
      name: "Cor de destaque Verde",
    });
    fireEvent.click(greenBtn);
    expect(greenBtn).toHaveAttribute("aria-pressed", "true");

    fireEvent.click(
      screen.getByRole("button", { name: "Salvar configurações" }),
    );
    expect(onSaveSettings).toHaveBeenCalledWith({
      outputDirectory: "C:/Argy/Audio",
      defaultAudioFormat: "mp3",
      defaultBitrateKbps: 320,
      accentColor: "green",
    });
  });

  it("disables save when output directory is blank", () => {
    render(
      <DesktopSettingsView
        onSaveSettings={vi.fn()}
        settings={{
          outputDirectory: "   ",
          defaultAudioFormat: "mp3",
          defaultBitrateKbps: 320,
        }}
      />,
    );

    expect(
      screen.getByRole("button", { name: "Salvar configurações" }),
    ).toBeDisabled();
  });

  it("triggers manual update check callback from settings when provided", () => {
    const onCheckForUpdates = vi.fn();
    render(
      <DesktopSettingsView
        onCheckForUpdates={onCheckForUpdates}
        onSaveSettings={vi.fn()}
        settings={{
          outputDirectory: "C:/Argy/Audio",
          defaultAudioFormat: "mp3",
          defaultBitrateKbps: 320,
        }}
      />,
    );

    fireEvent.click(
      screen.getByRole("button", { name: "Verificar atualizações" }),
    );
    expect(onCheckForUpdates).toHaveBeenCalledTimes(1);
  });
});
