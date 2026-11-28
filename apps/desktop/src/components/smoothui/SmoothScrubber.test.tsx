import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { clampPlaybackPosition, SmoothScrubber } from "./SmoothScrubber";

describe("SmoothScrubber", () => {
  it("clamps playback position to [0, duration]", () => {
    expect(clampPlaybackPosition(-10, 180)).toBe(0);
    expect(clampPlaybackPosition(250, 180)).toBe(180);
    expect(clampPlaybackPosition(50, 0)).toBe(0);
  });

  it("renders formatted timestamps and forwards seek changes", () => {
    const onSeek = vi.fn();
    render(
      <SmoothScrubber
        currentSeconds={65}
        durationSeconds={185}
        onSeek={onSeek}
      />,
    );

    expect(screen.getByText("01:05")).toBeInTheDocument();
    expect(screen.getByText("03:05")).toBeInTheDocument();

    const slider = screen.getByRole("slider", {
      name: "Progresso de reprodução",
    });
    fireEvent.change(slider, { target: { value: "120" } });
    expect(onSeek).toHaveBeenCalledWith(120);
  });

  it("disables slider when duration is zero", () => {
    render(
      <SmoothScrubber
        currentSeconds={0}
        durationSeconds={0}
        onSeek={vi.fn()}
      />,
    );

    expect(
      screen.getByRole("slider", { name: "Progresso de reprodução" }),
    ).toBeDisabled();
  });
});
