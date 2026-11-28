import { act, fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it } from "vitest";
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
});
