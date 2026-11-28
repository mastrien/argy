import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import {
  SmoothAnimatedStepper,
  type SmoothStepperStep,
} from "./SmoothAnimatedStepper";

describe("SmoothAnimatedStepper", () => {
  it("renders all pipeline steps including temp-file deletion transparency", () => {
    const steps: readonly SmoothStepperStep[] = [
      {
        id: "validate",
        label: "Validar link do Drive",
        detail: "video/mp4 confirmado",
        status: "completed",
      },
      {
        id: "temp-video",
        label: "Baixar vídeo temporário",
        detail: "temp-8f2a.mp4 (42 MB)",
        status: "completed",
      },
      {
        id: "convert",
        label: "Extrair áudio OPUS",
        detail: "160 kbps em andamento",
        status: "active",
      },
      {
        id: "cleanup",
        label: "Apagar vídeo temporário",
        detail: "Aguardando conversão",
        status: "pending",
      },
    ];

    render(<SmoothAnimatedStepper steps={steps} />);

    expect(screen.getByText("Baixar vídeo temporário")).toBeInTheDocument();
    expect(screen.getByText("temp-8f2a.mp4 (42 MB)")).toBeInTheDocument();
    expect(screen.getByText("Apagar vídeo temporário")).toBeInTheDocument();
    const listItems = screen.getAllByRole("listitem");
    expect(listItems[2]).toHaveAttribute("data-step-status", "active");
  });
});
