import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { TransparentDownloadPreviewPanel } from "./TransparentDownloadPreviewPanel";

describe("TransparentDownloadPreviewPanel", () => {
  it("renders empty state when no downloads exist", () => {
    render(
      <TransparentDownloadPreviewPanel
        previewState="empty"
        sectionLabel="Downloads"
      />,
    );

    expect(
      screen.getByText("Nenhum item em downloads ainda"),
    ).toBeInTheDocument();
  });

  it("renders loading and progress states with temp video visibility", () => {
    const { rerender } = render(
      <TransparentDownloadPreviewPanel
        previewState="loading"
        sectionLabel="Downloads"
      />,
    );
    expect(screen.getByText("Temporário visível")).toBeInTheDocument();
    expect(
      screen.getByRole("progressbar", { name: "Extraindo áudio com ffmpeg" }),
    ).not.toHaveAttribute("aria-valuenow");

    rerender(
      <TransparentDownloadPreviewPanel
        previewState="progress"
        sectionLabel="Downloads"
      />,
    );
    expect(
      screen.getByRole("progressbar", { name: "Extraindo áudio com ffmpeg" }),
    ).toHaveAttribute("aria-valuenow", "62");
  });

  it("renders completed and error states", () => {
    const { rerender } = render(
      <TransparentDownloadPreviewPanel
        previewState="completed"
        sectionLabel="Downloads"
      />,
    );
    expect(screen.getByText("Temporário apagado")).toBeInTheDocument();
    expect(screen.getByText("Exclusão confirmada")).toBeInTheDocument();

    rerender(
      <TransparentDownloadPreviewPanel
        previewState="error"
        sectionLabel="Downloads"
      />,
    );
    expect(
      screen.getByText(
        "Download cancelado: o link do Google Drive não é um vídeo",
      ),
    ).toBeInTheDocument();
  });
});
