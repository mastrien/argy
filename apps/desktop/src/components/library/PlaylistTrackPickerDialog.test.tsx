import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { PlaylistTrackPickerDialog } from "./PlaylistTrackPickerDialog";
import { buildPickerSampleTrack } from "./pickerSampleTracks";

const ITEMS = [
  buildPickerSampleTrack("m1", "Alfa"),
  buildPickerSampleTrack("m2", "Beta"),
  buildPickerSampleTrack("m3", "Gama"),
  buildPickerSampleTrack("p1", "Episódio", "podcast"),
];

function renderPicker(onAdd = vi.fn().mockResolvedValue(undefined)) {
  const onClose = vi.fn();
  render(
    <PlaylistTrackPickerDialog
      items={ITEMS}
      onAdd={onAdd}
      onClose={onClose}
      playlistName="Treino"
      trackIdsInPlaylist={["m1"]}
    />,
  );
  return { onAdd, onClose };
}

const checkbox = (title: string) => screen.getByRole("checkbox", { name: new RegExp(title) });
const click = (name: string) => fireEvent.click(screen.getByRole("button", { name }));

describe("PlaylistTrackPickerDialog", () => {
  it("adds the picked tracks in selection order and closes", async () => {
    const { onAdd, onClose } = renderPicker();
    expect(checkbox("Alfa")).toBeDisabled();
    expect(screen.getByRole("button", { name: "Adicionar (0)" })).toBeDisabled();

    fireEvent.click(checkbox("Gama"));
    fireEvent.click(checkbox("Beta"));
    click("Adicionar (2)");

    expect(onAdd).toHaveBeenCalledWith(["m3", "m2"]);
    await waitFor(() => expect(onClose).toHaveBeenCalledTimes(1));
  });

  it("toggles only the visible tracks, keeping the rest of the selection", () => {
    renderPicker();
    fireEvent.click(checkbox("Episódio"));
    fireEvent.change(screen.getByLabelText("Categoria"), { target: { value: "music" } });

    click("Selecionar visíveis");
    expect(screen.getByRole("button", { name: "Adicionar (3)" })).toBeEnabled();
    click("Desmarcar visíveis");
    expect(screen.getByRole("button", { name: "Adicionar (1)" })).toBeEnabled();

    fireEvent.change(screen.getByLabelText("Buscar faixas"), { target: { value: "zzz" } });
    expect(screen.getByText("Nenhuma faixa encontrada.")).toBeInTheDocument();
  });

  it("keeps the selection and shows the error when adding fails", async () => {
    const onAdd = vi.fn().mockRejectedValue({ code: "DB", message: "banco ocupado" });
    const { onClose } = renderPicker(onAdd);

    fireEvent.click(checkbox("Beta"));
    click("Adicionar (1)");

    expect(await screen.findByText("banco ocupado")).toBeInTheDocument();
    expect(checkbox("Beta")).toBeChecked();
    expect(onClose).not.toHaveBeenCalled();
  });

  it("tells an empty library apart from an empty search", () => {
    render(
      <PlaylistTrackPickerDialog
        items={[]}
        onAdd={vi.fn()}
        onClose={vi.fn()}
        playlistName="Treino"
        trackIdsInPlaylist={[]}
      />,
    );

    expect(screen.getByText("Sua biblioteca está vazia.")).toBeInTheDocument();
  });

  it("closes with Escape, but not while saving", () => {
    const { onClose } = renderPicker(vi.fn(() => new Promise<void>(() => undefined)));
    fireEvent.keyDown(document, { key: "Escape" });
    expect(onClose).toHaveBeenCalledTimes(1);

    fireEvent.click(checkbox("Beta"));
    click("Adicionar (1)");
    fireEvent.keyDown(document, { key: "Escape" });

    expect(onClose).toHaveBeenCalledTimes(1);
  });
});
