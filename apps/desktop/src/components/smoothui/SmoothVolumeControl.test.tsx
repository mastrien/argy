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

  it("switches speaker icon across muted, low (<50%), and high (>=50%) volume", () => {
    const { container, rerender } = render(
      <SmoothVolumeControl
        isMuted
        onChangeVolume={vi.fn()}
        onToggleMute={vi.fn()}
        volume={0.75}
      />,
    );
    const mutedIcon = container.querySelector("svg[data-volume-icon='muted']");
    expect(mutedIcon).not.toBeNull();
    const mutedMarkup = mutedIcon?.innerHTML;

    rerender(
      <SmoothVolumeControl
        isMuted={false}
        onChangeVolume={vi.fn()}
        onToggleMute={vi.fn()}
        volume={0.49}
      />,
    );
    const lowIcon = container.querySelector("svg[data-volume-icon='low']");
    expect(lowIcon).not.toBeNull();
    const lowMarkup = lowIcon?.innerHTML;

    rerender(
      <SmoothVolumeControl
        isMuted={false}
        onChangeVolume={vi.fn()}
        onToggleMute={vi.fn()}
        volume={0.5}
      />,
    );
    const highIcon = container.querySelector("svg[data-volume-icon='high']");
    expect(highIcon).not.toBeNull();
    const highMarkup = highIcon?.innerHTML;

    expect(mutedMarkup).not.toBe(lowMarkup);
    expect(lowMarkup).not.toBe(highMarkup);
    expect(mutedMarkup).not.toBe(highMarkup);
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
