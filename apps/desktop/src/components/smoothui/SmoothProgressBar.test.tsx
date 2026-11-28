import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import {
  clampProgressPercentage,
  SmoothProgressBar,
} from "./SmoothProgressBar";

describe("SmoothProgressBar", () => {
  it("clamps out-of-range values between 0 and 100", () => {
    expect(clampProgressPercentage(-25)).toBe(0);
    expect(clampProgressPercentage(142)).toBe(100);
    expect(clampProgressPercentage(Number.NaN)).toBe(0);
    expect(clampProgressPercentage(63.6)).toBe(64);
  });

  it("exposes accessible progressbar attributes for determinate values", () => {
    render(
      <SmoothProgressBar
        label="Convertendo para FLAC"
        showPercentage
        tone="info"
        value={140}
      />,
    );

    const bar = screen.getByRole("progressbar", {
      name: "Convertendo para FLAC",
    });
    expect(bar).toHaveAttribute("aria-valuenow", "100");
    expect(bar).toHaveAttribute("aria-valuemin", "0");
    expect(bar).toHaveAttribute("aria-valuemax", "100");
    expect(screen.getByText("100%")).toBeInTheDocument();
  });

  it("omits aria-valuenow when indeterminate", () => {
    render(
      <SmoothProgressBar
        indeterminate
        label="Validando link do Google Drive"
      />,
    );

    const bar = screen.getByRole("progressbar", {
      name: "Validando link do Google Drive",
    });
    expect(bar).not.toHaveAttribute("aria-valuenow");
  });
});
