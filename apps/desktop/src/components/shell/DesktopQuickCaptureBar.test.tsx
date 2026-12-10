import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { DesktopQuickCaptureBar } from "./DesktopQuickCaptureBar";

const field = () => screen.getByLabelText("URL do YouTube ou Google Drive");
const button = (name: string) => screen.getByRole("button", { name });

describe("DesktopQuickCaptureBar paste and clear", () => {
  it("pastes the trimmed clipboard link and clears it", async () => {
    const onSubmitUrl = vi.fn();
    render(
      <DesktopQuickCaptureBar
        onSubmitUrl={onSubmitUrl}
        readClipboardText={() => Promise.resolve("  https://youtu.be/abc \n")}
      />,
    );
    expect(button("Limpar")).toBeDisabled();

    fireEvent.click(button("Colar"));

    await waitFor(() => expect(field()).toHaveValue("https://youtu.be/abc"));
    expect(button("Adicionar download")).toBeEnabled();
    expect(onSubmitUrl).not.toHaveBeenCalled();

    fireEvent.click(button("Limpar"));
    expect(field()).toHaveValue("");
  });

  it("keeps the typed link when the clipboard is empty", async () => {
    const readClipboardText = vi.fn().mockResolvedValue("   ");
    render(
      <DesktopQuickCaptureBar
        initialUrl="https://youtu.be/typed"
        readClipboardText={readClipboardText}
      />,
    );

    fireEvent.click(button("Colar"));

    await waitFor(() => expect(readClipboardText).toHaveBeenCalled());
    expect(field()).toHaveValue("https://youtu.be/typed");
  });

  it("explains a denied clipboard read and forgets it on typing", async () => {
    render(
      <DesktopQuickCaptureBar readClipboardText={() => Promise.reject(new Error("negado"))} />,
    );

    fireEvent.click(button("Colar"));
    expect(await screen.findByRole("alert")).toHaveTextContent("Ctrl+V");

    fireEvent.change(field(), { target: { value: "h" } });
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("disables both actions while submitting", () => {
    render(<DesktopQuickCaptureBar initialUrl="https://youtu.be/abc" isSubmitting />);

    expect(button("Colar")).toBeDisabled();
    expect(button("Limpar")).toBeDisabled();
  });
});
