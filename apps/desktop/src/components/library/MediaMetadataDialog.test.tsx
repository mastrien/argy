import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { MediaMetadataDialog } from "./MediaMetadataDialog";

const ITEM: LibraryMediaItem = {
  id: "m1",
  title: "Episódio 1",
  author: "Série",
  sourceUrl: "https://youtu.be/m1",
  sourceProvider: "youtube",
  durationSeconds: 1800,
  category: "podcast",
  isCategoryManual: false,
  audioFormat: "mp3",
  bitrateKbps: 320,
  filePath: "C:/Argy/m1.mp3",
  coverArtPath: null,
  lastPositionSeconds: 0,
  createdAtEpochMs: 100,
};

function renderDialog(onSave = vi.fn().mockResolvedValue(undefined)) {
  const onClose = vi.fn();
  render(<MediaMetadataDialog item={ITEM} onClose={onClose} onSave={onSave} />);
  return { onClose, onSave };
}

describe("MediaMetadataDialog", () => {
  it("saves with Enter and closes, labelling the podcast author as collection", async () => {
    const user = userEvent.setup();
    const { onClose, onSave } = renderDialog();
    expect(screen.getByLabelText("Título")).toHaveFocus();

    await user.clear(screen.getByLabelText("Coleção"));
    await user.type(screen.getByLabelText("Coleção"), "Nova Série{Enter}");

    expect(onSave).toHaveBeenCalledWith({
      title: "Episódio 1",
      author: "Nova Série",
      playbackStartSeconds: 0,
      playbackEndSeconds: null,
    });
    await waitFor(() => expect(onClose).toHaveBeenCalledTimes(1));
  });

  it("keeps what was typed and shows the command error", async () => {
    const onSave = vi.fn().mockRejectedValue({ code: "IO_ERROR", message: "arquivo em uso" });
    const { onClose } = renderDialog(onSave);

    fireEvent.change(screen.getByLabelText("Título"), { target: { value: "Outro" } });
    fireEvent.click(screen.getByRole("button", { name: "Salvar" }));

    expect(await screen.findByText("arquivo em uso")).toBeInTheDocument();
    expect(screen.getByLabelText("Título")).toHaveValue("Outro");
    expect(onClose).not.toHaveBeenCalled();
  });

  it("cannot be closed or resubmitted while saving", () => {
    const onSave = vi.fn(() => new Promise<void>(() => undefined));
    const { onClose } = renderDialog(onSave);

    fireEvent.click(screen.getByRole("button", { name: "Salvar" }));
    fireEvent.keyDown(document, { key: "Escape" });
    fireEvent.submit(screen.getByRole("dialog"));

    expect(onClose).not.toHaveBeenCalled();
    expect(onSave).toHaveBeenCalledTimes(1);
    expect(screen.getByRole("button", { name: "Cancelar" })).toBeDisabled();
  });

  it("lets double clicks select text inside the fields", () => {
    renderDialog();
    const field = screen.getByLabelText("Título");

    expect(fireEvent.mouseDown(field, { detail: 2 })).toBe(true);
    expect(fireEvent.mouseDown(screen.getByRole("dialog"), { detail: 1 })).toBe(false);
  });

  it("sends the playback window and explains an invalid one", async () => {
    const { onSave } = renderDialog();
    const start = screen.getByLabelText("Início");
    const end = screen.getByLabelText("Fim");

    fireEvent.change(start, { target: { value: "1:00" } });
    fireEvent.change(end, { target: { value: "30" } });
    fireEvent.click(screen.getByRole("button", { name: "Salvar" }));
    expect(await screen.findByText("O fim deve ser maior que o início.")).toBeInTheDocument();
    expect(onSave).not.toHaveBeenCalled();

    fireEvent.change(end, { target: { value: "20:00" } });
    fireEvent.click(screen.getByRole("button", { name: "Salvar" }));
    await waitFor(() =>
      expect(onSave).toHaveBeenCalledWith(
        expect.objectContaining({ playbackStartSeconds: 60, playbackEndSeconds: 1200 }),
      ),
    );
  });

  it("cancels with Escape and refuses a blank title", () => {
    const { onClose, onSave } = renderDialog();

    fireEvent.change(screen.getByLabelText("Título"), { target: { value: "  " } });
    expect(screen.getByRole("button", { name: "Salvar" })).toBeDisabled();
    fireEvent.submit(screen.getByRole("dialog"));
    fireEvent.keyDown(document, { key: "Escape" });

    expect(onSave).not.toHaveBeenCalled();
    expect(onClose).toHaveBeenCalledTimes(1);
  });
});
