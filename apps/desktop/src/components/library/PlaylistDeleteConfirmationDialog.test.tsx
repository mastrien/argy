import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { PlaylistDeleteConfirmationDialog } from "./PlaylistDeleteConfirmationDialog";

const PLAYLIST = { id: "pl-1", name: "Favoritas", trackCount: 3, createdAtEpochMs: 100 };

function renderDialog(trackCount = PLAYLIST.trackCount) {
  const onCancel = vi.fn();
  const onConfirm = vi.fn();
  render(
    <PlaylistDeleteConfirmationDialog
      onCancel={onCancel}
      onConfirm={onConfirm}
      playlist={{ ...PLAYLIST, trackCount }}
    />,
  );
  return { onCancel, onConfirm };
}

const clickButton = (name: string, detail = 1) =>
  fireEvent.click(screen.getByRole("button", { name }), { detail });

describe("PlaylistDeleteConfirmationDialog", () => {
  it("only confirms after both steps", () => {
    const { onConfirm } = renderDialog();

    clickButton("Continuar");
    expect(onConfirm).not.toHaveBeenCalled();
    expect(screen.getByRole("alertdialog")).toHaveTextContent("(3 faixas)");

    clickButton("Excluir playlist");
    expect(onConfirm).toHaveBeenCalledTimes(1);
  });

  it("ignores the second click of a double click on the final button", () => {
    const { onConfirm } = renderDialog();

    clickButton("Continuar");
    clickButton("Excluir playlist", 2);

    expect(onConfirm).not.toHaveBeenCalled();
  });

  it("keeps focus on cancel in each step and cancels with Escape", () => {
    const { onCancel, onConfirm } = renderDialog();
    const cancel = screen.getByRole("button", { name: "Cancelar" });
    expect(cancel).toHaveFocus();

    screen.getByRole("button", { name: "Continuar" }).focus();
    clickButton("Continuar");
    expect(cancel).toHaveFocus();

    fireEvent.keyDown(cancel, { key: "Escape" });
    expect(onCancel).toHaveBeenCalledTimes(1);
    expect(onConfirm).not.toHaveBeenCalled();
  });

  it("wraps Tab inside the dialog", () => {
    renderDialog();
    const cancel = screen.getByRole("button", { name: "Cancelar" });
    const proceed = screen.getByRole("button", { name: "Continuar" });

    fireEvent.keyDown(cancel, { key: "Tab", shiftKey: true });
    expect(proceed).toHaveFocus();
    fireEvent.keyDown(proceed, { key: "Tab" });
    expect(cancel).toHaveFocus();
  });

  it.each([
    [0, "(vazia)"],
    [1, "(1 faixa)"],
  ])("describes a playlist with %i tracks", (trackCount, label) => {
    renderDialog(trackCount);
    clickButton("Continuar");
    expect(screen.getByRole("alertdialog")).toHaveTextContent(label);
  });
});
