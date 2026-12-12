import { act, fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryMusicPackageAdapter } from "@/adapters/musicPackageAdapters";
import type { MusicPackagePort } from "@/services/musicPackagePort";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { defaultPackageName } from "@/domain/musicPackage";
import { MusicPackagesSection } from "./MusicPackagesSection";
import { useMusicPackages } from "./useMusicPackages";
import { SAMPLE_PACKAGE_TRACKS } from "./samplePackageTracks";

const ITEMS = [buildPickerSampleTrack("a", "Alfa"), buildPickerSampleTrack("b", "Beta")];

function Harness({
  port,
  onLibraryChanged,
  items = ITEMS,
}: {
  items?: typeof ITEMS;
  port: MusicPackagePort;
  onLibraryChanged: () => void;
}) {
  const packages = useMusicPackages({ port, items, onLibraryChanged });
  return <MusicPackagesSection items={items} packages={packages} />;
}

function renderSection() {
  const port = new InMemoryMusicPackageAdapter(SAMPLE_PACKAGE_TRACKS);
  const onLibraryChanged = vi.fn();
  render(<Harness onLibraryChanged={onLibraryChanged} port={port} />);
  return { port, onLibraryChanged };
}

// A ação continua depois do clique: o act espera o que ela dispara.
const click = (name: string) =>
  act(async () => {
    fireEvent.click(screen.getByRole("button", { name }));
  });

describe("MusicPackagesSection", () => {
  it("names the package with the local date and time", () => {
    expect(defaultPackageName(new Date(2026, 0, 5, 7, 8, 9))).toBe(
      "argy-pacote-20260105-070809.zip",
    );
  });

  it("does not offer to export a track whose audio is not here", async () => {
    const items = [...ITEMS, { ...buildPickerSampleTrack("c", "Gama"), filePath: "" }];
    const port = new InMemoryMusicPackageAdapter(SAMPLE_PACKAGE_TRACKS);
    render(<Harness items={items} onLibraryChanged={vi.fn()} port={port} />);

    await click("Exportar faixas");

    expect(screen.getByRole("button", { name: "Exportar (2)" })).toBeInTheDocument();
    expect(screen.queryByText("Gama")).not.toBeInTheDocument();
  });

  it("exports only the chosen tracks and reports missing files", async () => {
    const { port } = renderSection();
    const add = vi.spyOn(port, "addExportTrack").mockResolvedValueOnce(false);

    await click("Exportar faixas");
    await click("Desmarcar tudo");
    expect(screen.getByRole("button", { name: "Exportar (0)" })).toBeDisabled();
    fireEvent.click(screen.getByRole("checkbox", { name: /Beta/ }));
    await click("Exportar (1)");

    expect(add.mock.calls).toEqual([["b"]]);
    expect(screen.getByRole("status")).toHaveTextContent(/faixas em C:\/Pacotes\/argy-pacote-/);
    expect(screen.getByText("Beta: arquivo de áudio não encontrado")).toBeInTheDocument();
  });

  it("imports the chosen tracks, listing duplicates and failures", async () => {
    const { port, onLibraryChanged } = renderSection();
    vi.spyOn(port, "importTrack")
      .mockResolvedValueOnce({ status: "duplicate", existingTitle: "Outra" })
      .mockRejectedValueOnce({ code: "IO", message: "disco cheio" });

    await click("Importar pacote");
    expect(screen.getByText(/parece já estar na biblioteca/)).toBeInTheDocument();
    expect(screen.getByRole("checkbox", { name: /Night Drive/ })).not.toBeChecked();
    await click("Selecionar tudo");
    await click("Importar (2)");

    expect(screen.getByRole("status")).toHaveTextContent("0 faixas importadas.");
    expect(screen.getByText('Ambient Wave: já existe como "Outra"')).toBeInTheDocument();
    expect(screen.getByText("Night Drive: disco cheio")).toBeInTheDocument();
    expect(onLibraryChanged).toHaveBeenCalledTimes(1);
  });

  it("undoes what was imported when cancelled", async () => {
    const { port } = renderSection();
    let release: () => void = () => undefined;
    vi.spyOn(port, "importTrack").mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          release = () => resolve({ status: "imported", mediaId: "media-t1" });
        }),
    );

    await click("Importar pacote");
    await click("Selecionar tudo");
    await click("Importar (2)");
    await click("Cancelar");
    expect(screen.getByText(/Cancelando/)).toBeInTheDocument();
    await act(async () => release());

    expect(port.discardedIds).toEqual(["media-t1"]);
    expect(screen.getByRole("status")).toHaveTextContent("cancelada");
  });

  it("aborts a cancelled export", async () => {
    const { port } = renderSection();
    const abort = vi.spyOn(port, "abortExport");
    const finish = vi.spyOn(port, "finishExport");
    let release: () => void = () => undefined;
    vi.spyOn(port, "addExportTrack").mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          release = () => resolve(true);
        }),
    );

    await click("Exportar faixas");
    await click("Exportar (2)");
    await click("Cancelar");
    await act(async () => release());

    expect(abort).toHaveBeenCalledTimes(1);
    expect(finish).not.toHaveBeenCalled();
  });

  it("stays put when the picker is closed and explains a bad package", async () => {
    const { port } = renderSection();
    vi.spyOn(port, "pickPackage").mockResolvedValueOnce(null);
    await click("Importar pacote");
    expect(screen.getByRole("button", { name: "Importar pacote" })).toBeInTheDocument();

    vi.spyOn(port, "inspectPackage").mockRejectedValueOnce({
      code: "INVALID_INPUT",
      message: "não é um pacote",
    });
    await click("Importar pacote");
    expect(screen.getByText("não é um pacote")).toBeInTheDocument();
  });

  it("does not write the file when cancelled during the last track", async () => {
    const { port } = renderSection();
    const finish = vi.spyOn(port, "finishExport");
    const abort = vi.spyOn(port, "abortExport");
    let release: () => void = () => undefined;
    vi.spyOn(port, "addExportTrack")
      .mockResolvedValueOnce(true)
      .mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            release = () => resolve(true);
          }),
      );

    await click("Exportar faixas");
    await click("Exportar (2)");
    await click("Cancelar");
    await act(async () => release());

    expect(finish).not.toHaveBeenCalled();
    expect(abort).toHaveBeenCalledTimes(1);
  });

  it("opens one picker at a time and shows that it is reading", async () => {
    const { port } = renderSection();
    let release: () => void = () => undefined;
    const inspect = vi.spyOn(port, "inspectPackage").mockImplementation(
      () =>
        new Promise((resolve) => {
          release = () => resolve([]);
        }),
    );
    const pick = vi.spyOn(port, "pickPackage");

    const button = screen.getByRole("button", { name: "Importar pacote" });
    await act(async () => {
      fireEvent.click(button);
      fireEvent.click(button);
    });
    expect(screen.getByText("Lendo pacote...")).toBeInTheDocument();
    await act(async () => release());

    expect(pick).toHaveBeenCalledTimes(1);
    expect(inspect).toHaveBeenCalledTimes(1);
  });
});
