import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it } from "vitest";
import { InMemoryDesktopUpdaterAdapter } from "./adapters/inMemoryDesktopUpdaterAdapter";
import { ArgyDesktopApp } from "./ArgyDesktopApp";

describe("ArgyDesktopApp", () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.classList.remove("dark");
  });

  it("renders completed shell state and toggles between dark and light themes", async () => {
    await act(async () => {
      render(<ArgyDesktopApp foundationStatus="ready" />);
    });

    expect(screen.getByText("Concluído")).toBeInTheDocument();
    const toggle = screen.getByRole("button", {
      name: "Alternar para tema claro",
    });
    fireEvent.click(toggle);

    expect(
      screen.getByRole("button", { name: "Alternar para tema escuro" }),
    ).toBeInTheDocument();
    expect(document.documentElement.classList.contains("dark")).toBe(false);
  });

  it("renders Drive validation cancellation notice in error status", async () => {
    await act(async () => {
      render(<ArgyDesktopApp foundationStatus="error" />);
    });

    expect(
      screen.getByText(
        "Download cancelado: o link do Google Drive não é um vídeo",
      ),
    ).toBeInTheDocument();
  });

  it("renders the live transparent downloads shell by default when foundationStatus is omitted", async () => {
    render(<ArgyDesktopApp />);

    expect(
      await screen.findByLabelText("Formato do próximo download"),
    ).toBeInTheDocument();
  });

  it("notifies the user with an Atualizar button when a new version is available and installs on click", async () => {
    const updaterPort = new InMemoryDesktopUpdaterAdapter({
      availableUpdate: {
        currentVersion: "0.1.0",
        availableVersion: "0.2.0",
        releaseNotes: "Atualização com correções do player.",
        publishedAt: "2026-11-28T20:00:00Z",
      },
    });

    render(<ArgyDesktopApp updaterPort={updaterPort} />);

    expect(
      await screen.findByText("Atualização disponível para o Argy Desktop"),
    ).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Atualizar" }));

    expect(
      await screen.findByText("Atualização pronta para reiniciar"),
    ).toBeInTheDocument();
    expect(updaterPort.installCalls).toBe(1);

    fireEvent.click(
      screen.getByRole("button", { name: "Reiniciar para concluir" }),
    );
    await waitFor(() => {
      expect(updaterPort.relaunchCalls).toBe(1);
    });
  });
});
