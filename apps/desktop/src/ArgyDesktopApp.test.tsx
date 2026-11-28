import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it } from "vitest";
import { ArgyDesktopApp } from "./ArgyDesktopApp";

describe("ArgyDesktopApp", () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.classList.remove("dark");
  });

  it("renders ready state and toggles between dark and light themes", () => {
    render(<ArgyDesktopApp foundationStatus="ready" />);

    expect(screen.getByText("Desktop pronto")).toBeInTheDocument();
    const toggle = screen.getByRole("button", { name: "Tema claro" });
    fireEvent.click(toggle);

    expect(
      screen.getByRole("button", { name: "Tema escuro" }),
    ).toBeInTheDocument();
    expect(document.documentElement.classList.contains("dark")).toBe(false);
  });

  it("renders error state badge and custom detail", () => {
    render(
      <ArgyDesktopApp
        foundationStatus="error"
        statusDetail="Sidecar ffmpeg indisponível."
      />,
    );

    expect(screen.getByText("Falha de inicialização")).toBeInTheDocument();
    expect(
      screen.getByText("Sidecar ffmpeg indisponível."),
    ).toBeInTheDocument();
  });
});
