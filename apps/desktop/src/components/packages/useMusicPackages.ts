import { useEffect, useRef, useState } from "react";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { defaultPackageName, type PackageTrackPreview } from "@/domain/musicPackage";
import type { MusicPackagePort } from "@/services/musicPackagePort";

export type PackageState =
  | { phase: "idle"; errorMessage?: string }
  | { phase: "choosingExport" }
  | { phase: "reading" }
  | { phase: "choosingImport"; path: string; tracks: readonly PackageTrackPreview[] }
  | { phase: "working"; label: string; done: number; total: number }
  | { phase: "done"; summary: string; notes: readonly string[] };

export interface UseMusicPackagesOptions {
  port: MusicPackagePort;
  items: readonly LibraryMediaItem[];
  onLibraryChanged: () => void;
  initialState?: PackageState;
}

export type MusicPackagesController = ReturnType<typeof useMusicPackages>;

function describeTrackCount(count: number): string {
  return count === 1 ? "1 faixa" : `${count} faixas`;
}

/** Vive no shell: trocar de seção não interrompe nem desfaz a operação. */
export function useMusicPackages({
  port,
  items,
  onLibraryChanged,
  initialState = { phase: "idle" },
}: UseMusicPackagesOptions) {
  const [state, setState] = useState<PackageState>(initialState);
  const isCancelledRef = useRef(false);
  const isBusyRef = useRef(false);
  // Sair da tela cancela o trabalho entre uma faixa e outra.
  useEffect(() => {
    isCancelledRef.current = false;
    return () => {
      isCancelledRef.current = true;
    };
  }, []);

  // Um seletor ou um trabalho por vez, mesmo com cliques repetidos.
  async function run(task: () => Promise<void>, fallback: string) {
    if (isBusyRef.current) {
      return;
    }
    isBusyRef.current = true;
    isCancelledRef.current = false;
    try {
      await task();
    } catch (error) {
      setState({ phase: "idle", errorMessage: describeDesktopCommandError(error, fallback) });
    } finally {
      isBusyRef.current = false;
    }
  }

  async function exportTracks(ids: readonly string[]) {
    const target = await port.pickExportTarget(defaultPackageName(new Date()));
    if (!target) {
      return;
    }
    const missing: string[] = [];
    await port.beginExport(target);
    try {
      for (const [index, id] of ids.entries()) {
        if (isCancelledRef.current) {
          await port.abortExport();
          return setState({ phase: "idle" });
        }
        setState({ phase: "working", label: "Exportando", done: index, total: ids.length });
        if (!(await port.addExportTrack(id))) {
          const title = items.find((item) => item.id === id)?.title ?? id;
          missing.push(`${title}: arquivo de áudio não encontrado`);
        }
      }
      // Cancelado durante a última faixa: o arquivo escolhido fica como estava.
      if (isCancelledRef.current) {
        await port.abortExport();
        return setState({ phase: "idle" });
      }
      const count = await port.finishExport();
      const summary = `${describeTrackCount(count)} em ${target}`;
      setState({ phase: "done", summary, notes: missing });
    } catch (error) {
      await port.abortExport();
      throw error;
    }
  }

  async function chooseImport() {
    const path = await port.pickPackage();
    if (path) {
      setState({ phase: "reading" });
      const tracks = await port.inspectPackage(path);
      setState({ phase: "choosingImport", path, tracks });
    }
  }

  async function importTracks(path: string, tracks: readonly PackageTrackPreview[]) {
    const imported: string[] = [];
    const notes: string[] = [];
    for (const [index, track] of tracks.entries()) {
      if (isCancelledRef.current) {
        break;
      }
      setState({ phase: "working", label: "Importando", done: index, total: tracks.length });
      try {
        const outcome = await port.importTrack(path, track.id);
        if (outcome.status === "imported") {
          imported.push(outcome.mediaId);
        } else {
          notes.push(`${track.title}: já existe como "${outcome.existingTitle}"`);
        }
      } catch (error) {
        notes.push(`${track.title}: ${describeDesktopCommandError(error, "falha")}`);
      }
    }
    await finishImport(imported, notes);
  }

  // Cancelar desfaz o que esta importação criou.
  async function finishImport(imported: string[], notes: string[]) {
    const wasCancelled = isCancelledRef.current;
    try {
      if (wasCancelled && imported.length > 0) {
        await port.discardImported(imported);
      }
    } finally {
      onLibraryChanged();
    }
    const summary = wasCancelled
      ? "Importação cancelada: nada foi adicionado."
      : `${describeTrackCount(imported.length)} ${imported.length === 1 ? "importada" : "importadas"}.`;
    setState({ phase: "done", summary, notes: wasCancelled ? [] : notes });
  }

  return {
    state,
    startExport: () => setState({ phase: "choosingExport" }),
    chooseImport: () => void run(chooseImport, "Não foi possível abrir o pacote."),
    exportSelected: (ids: readonly string[]) =>
      void run(() => exportTracks(ids), "Não foi possível exportar."),
    importSelected: (ids: readonly string[]) => {
      if (state.phase !== "choosingImport") {
        return;
      }
      const chosen = state.tracks.filter((track) => ids.includes(track.id));
      void run(() => importTracks(state.path, chosen), "Não foi possível importar.");
    },
    cancel: () => {
      isCancelledRef.current = true;
      // A faixa em andamento ainda termina: a tela diz que o pedido valeu.
      setState((current) =>
        current.phase === "working" ? { ...current, label: "Cancelando" } : current,
      );
    },
    close: () => setState({ phase: "idle" }),
  };
}
