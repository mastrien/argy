import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { SmoothButton } from "./SmoothButton";

describe("SmoothButton", () => {
  it("invokes onClick when enabled", () => {
    const onClick = vi.fn();
    render(
      <SmoothButton color="accent" onClick={onClick} variant="candy">
        Baixar áudio
      </SmoothButton>,
    );

    const button = screen.getByRole("button", { name: "Baixar áudio" });
    expect(button).toHaveAttribute("data-variant", "candy");
    fireEvent.click(button);
    expect(onClick).toHaveBeenCalledTimes(1);
  });

  it("disables interaction and sets aria-busy when loading", () => {
    const onClick = vi.fn();
    render(
      <SmoothButton loading onClick={onClick} variant="solid">
        Processando
      </SmoothButton>,
    );

    const button = screen.getByRole("button", { name: "Processando" });
    expect(button).toBeDisabled();
    expect(button).toHaveAttribute("aria-busy", "true");
    fireEvent.click(button);
    expect(onClick).not.toHaveBeenCalled();
  });
});
