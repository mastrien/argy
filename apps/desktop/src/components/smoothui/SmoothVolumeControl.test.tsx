import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { SmoothVolumeControl } from "./SmoothVolumeControl";

describe("SmoothVolumeControl", () => {
  it("renders volume slider and emits normalized volume on change", () => {
    const onChangeVolume = vi.fn();
    const onToggleMute = vi.fn();

    render(
      <SmoothVolumeControl
        onChangeVolume={onChangeVolume}
        onToggleMute={onToggleMute}
        volume={0.8}
      />,
    );

    expect(screen.getByText("80%")).toBeInTheDocument();
    const muteButton = screen.getByRole("button", { name: "Silenciar" });
    expect(muteButton).toHaveAttribute("aria-pressed", "false");

    const slider = screen.getByRole("slider", { name: "Volume" });
    expect(slider).toHaveValue("80");
    expect(slider).toHaveAttribute("aria-valuetext", "80%");

    fireEvent.change(slider, { target: { value: "45" } });
    expect(onChangeVolume).toHaveBeenCalledWith(0.45);

    fireEvent.click(muteButton);
    expect(onToggleMute).toHaveBeenCalledTimes(1);
  });

  it("displays muted state at 0% with unmute label", () => {
    render(
      <SmoothVolumeControl
        isMuted
        onChangeVolume={vi.fn()}
        onToggleMute={vi.fn()}
        volume={0.75}
      />,
    );

    expect(screen.getByText("0%")).toBeInTheDocument();
    const unmuteButton = screen.getByRole("button", { name: "Ativar som" });
    expect(unmuteButton).toHaveAttribute("aria-pressed", "true");

    const slider = screen.getByRole("slider", { name: "Volume" });
    expect(slider).toHaveValue("0");
    expect(slider).toHaveAttribute("aria-valuetext", "Silenciado (0%)");
  });

  it("treats zero volume as muted even when isMuted is false", () => {
    render(
      <SmoothVolumeControl
        isMuted={false}
        onChangeVolume={vi.fn()}
        onToggleMute={vi.fn()}
        volume={0}
      />,
    );

    expect(screen.getByRole("button", { name: "Ativar som" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
    expect(screen.getByRole("slider", { name: "Volume" })).toHaveAttribute(
      "aria-valuetext",
      "Silenciado (0%)",
    );
  });

  it("disables both button and slider when disabled", () => {
    render(
      <SmoothVolumeControl
        disabled
        onChangeVolume={vi.fn()}
        onToggleMute={vi.fn()}
        volume={0.5}
      />,
    );

    expect(screen.getByRole("button", { name: "Silenciar" })).toBeDisabled();
    expect(screen.getByRole("slider", { name: "Volume" })).toBeDisabled();
  });
});
