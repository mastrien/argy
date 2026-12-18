import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryAudioDeduplicationAdapter } from "@/adapters/audioDeduplicationAdapters";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { AudioDeduplicationSection } from "./AudioDeduplicationSection";

const ITEMS = [
  buildPickerSampleTrack("a", "Alfa"),
  buildPickerSampleTrack("b", "Beta"),
  buildPickerSampleTrack("c", "Gama"),
];
const SOURCE_INFO = {
  a: { sourceKey: "youtube:same", sizeBytes: 2048 },
  b: { sourceKey: "youtube:same", sizeBytes: 1024 },
};

function renderSection(items = ITEMS) {
  const port = new InMemoryAudioDeduplicationAdapter(
    new InMemoryDesktopLibraryAdapter({ initialItems: ITEMS }),
    SOURCE_INFO,
  );
  const remove = vi.spyOn(port, "removeDuplicate");
  const onLibraryChanged = vi.fn();
  render(
    <AudioDeduplicationSection items={items} onLibraryChanged={onLibraryChanged} port={port} />,
  );
  return { port, remove, onLibraryChanged };
}

const click = (name: string) => fireEvent.click(screen.getByRole("button", { name }));

describe("AudioDeduplicationSection", () => {
  it("leaves entries without audio out instead of calling them unreadable", async () => {
    const onlyOnPhone = { ...buildPickerSampleTrack("d", "Delta"), filePath: "" };
    renderSection([...ITEMS, onlyOnPhone]);

    click("Verificar duplicatas");

    // Só "c" fica sem link verificável: a entrada vazia nem é consultada.
    expect(await screen.findByText(/1 faixas não puderam ser verificadas/)).toBeInTheDocument();
  });

  it("scans, keeps the chosen copy and removes only after confirming", async () => {
    const { remove, onLibraryChanged } = renderSection();

    click("Verificar duplicatas");
    expect(await screen.findByText(/1 cópias a remover, liberando 1 KB/)).toBeInTheDocument();
    expect(screen.getByText(/1 faixas não puderam ser verificadas/)).toBeInTheDocument();
    fireEvent.click(screen.getByRole("radio", { name: /Beta/ }));
    click("Remover duplicatas (1)");
    fireEvent.click(screen.getByRole("button", { name: "Confirmar remoção" }), { detail: 2 });
    expect(remove).not.toHaveBeenCalled();
    click("Confirmar remoção");

    expect(await screen.findByText(/^1 cópias removidas, 2 KB/)).toBeInTheDocument();
    expect(remove).toHaveBeenCalledWith("b", "a");
    expect(onLibraryChanged).toHaveBeenCalledTimes(1);
    click("Fechar");
    expect(screen.getByRole("button", { name: "Verificar duplicatas" })).toBeInTheDocument();
  });

  it("reports a copy that could not be removed", async () => {
    const { remove } = renderSection();
    remove.mockRejectedValue({ code: "IO", message: "arquivo em uso" });

    click("Verificar duplicatas");
    await screen.findByText(/1 cópias a remover/);
    click("Remover duplicatas (1)");
    click("Confirmar remoção");

    expect(await screen.findByText("Beta: arquivo em uso")).toBeInTheDocument();
    expect(screen.getByText(/^0 cópias removidas/)).toBeInTheDocument();
  });

  it("can be cancelled while scanning and explains a failed scan", async () => {
    const { port } = renderSection();
    const resolve = vi
      .spyOn(port, "resolveSourceInfo")
      .mockImplementationOnce(() => new Promise((done) => setTimeout(() => done(null), 10)));

    click("Verificar duplicatas");
    click("Cancelar");
    expect(await screen.findByRole("button", { name: "Verificar duplicatas" })).toBeEnabled();
    expect(resolve).toHaveBeenCalledTimes(1);

    resolve.mockRejectedValueOnce({ code: "X", message: "banco indisponível" });
    click("Verificar duplicatas");
    expect(await screen.findByText("banco indisponível")).toBeInTheDocument();
  });

  it("only undoes the confirmation on cancel, and stops removing when asked", async () => {
    const { remove } = renderSection();
    remove.mockImplementation(() => new Promise((done) => setTimeout(() => done(1), 10)));

    click("Verificar duplicatas");
    await screen.findByText(/1 cópias a remover/);
    click("Remover duplicatas (1)");
    click("Cancelar");
    expect(screen.getByRole("button", { name: "Remover duplicatas (1)" })).toBeInTheDocument();
    expect(remove).not.toHaveBeenCalled();

    click("Remover duplicatas (1)");
    click("Confirmar remoção");
    click("Cancelar");
    expect(await screen.findByText(/^1 cópias removidas/)).toBeInTheDocument();
  });
});
