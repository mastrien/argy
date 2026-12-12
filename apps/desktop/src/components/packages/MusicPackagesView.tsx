import { PackageOpen, PackagePlus } from "lucide-react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { SmoothProgressBar } from "@/components/smoothui/SmoothProgressBar";
import { formatBytesCompact } from "@/domain/downloadJobModel";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { TrackSelectionList } from "./TrackSelectionList";
import type { PackageState } from "./useMusicPackages";

export interface MusicPackagesViewProps {
  state: PackageState;
  items: readonly LibraryMediaItem[];
  onStartExport: () => void;
  onChooseImport: () => void;
  onExport: (ids: readonly string[]) => void;
  onImport: (ids: readonly string[]) => void;
  onCancel: () => void;
  onClose: () => void;
}

export function MusicPackagesView(props: MusicPackagesViewProps) {
  return (
    <section
      aria-label="Pacotes de música"
      className="flex flex-col gap-3 rounded-2xl border border-border bg-card p-4"
    >
      <div>
        <h2 className="text-sm font-semibold text-foreground">Pacotes de música</h2>
        <p className="text-xs text-muted-foreground">
          Leve faixas para outro computador ou para o celular em um arquivo .zip.
        </p>
      </div>
      <PackageStep {...props} />
    </section>
  );
}

function PackageStep(props: MusicPackagesViewProps) {
  const { state } = props;
  if (state.phase === "idle") {
    return <IdleStep {...props} errorMessage={state.errorMessage} />;
  }
  if (state.phase === "reading") {
    return <SmoothProgressBar indeterminate label="Lendo pacote..." />;
  }
  if (state.phase === "choosingExport") {
    return (
      <TrackSelectionList
        confirmLabel="Exportar"
        key="export"
        onCancel={props.onClose}
        onConfirm={props.onExport}
        tracks={props.items.map((item) => ({
          id: item.id,
          title: item.title,
          detail: `${item.author} • ${formatDurationTimestamp(item.durationSeconds)}`,
        }))}
      />
    );
  }
  if (state.phase === "choosingImport") {
    return (
      <TrackSelectionList
        confirmLabel="Importar"
        key="import"
        onCancel={props.onClose}
        onConfirm={props.onImport}
        tracks={state.tracks.map((track) => ({
          id: track.id,
          title: track.title,
          // Importar de novo o que já parece estar lá duplicaria a faixa.
          initiallySelected: !track.alreadyInLibrary,
          detail: `${track.author} • ${formatBytesCompact(track.audioBytes)}${
            track.alreadyInLibrary ? " • parece já estar na biblioteca" : ""
          }`,
        }))}
      />
    );
  }
  return state.phase === "working" ? (
    <>
      <SmoothProgressBar
        label={`${state.label}: ${state.done} de ${state.total}`}
        value={(100 * state.done) / Math.max(1, state.total)}
      />
      <SmoothButton className="self-start" onClick={props.onCancel} size="sm" variant="ghost">
        Cancelar
      </SmoothButton>
    </>
  ) : (
    <DoneStep notes={state.notes} onClose={props.onClose} summary={state.summary} />
  );
}

function IdleStep({
  errorMessage,
  items,
  onStartExport,
  onChooseImport,
}: MusicPackagesViewProps & { errorMessage?: string }) {
  return (
    <>
      {errorMessage ? (
        <SmoothAlert description={errorMessage} title="Erro no pacote" variant="destructive" />
      ) : null}
      <div className="flex flex-wrap gap-2">
        <SmoothButton
          disabled={items.length === 0}
          onClick={onStartExport}
          prefix={<PackagePlus />}
          size="sm"
          variant="outline"
        >
          Exportar faixas
        </SmoothButton>
        <SmoothButton
          onClick={onChooseImport}
          prefix={<PackageOpen />}
          size="sm"
          variant="outline"
        >
          Importar pacote
        </SmoothButton>
      </div>
    </>
  );
}

function DoneStep({
  summary,
  notes,
  onClose,
}: {
  summary: string;
  notes: readonly string[];
  onClose: () => void;
}) {
  return (
    <>
      <p className="text-sm break-all text-foreground" role="status">
        {summary}
      </p>
      {notes.length > 0 ? (
        <ul className="max-h-40 overflow-y-auto text-xs text-muted-foreground">
          {notes.map((note, index) => (
            <li key={`${index}-${note}`}>{note}</li>
          ))}
        </ul>
      ) : null}
      <SmoothButton className="self-start" onClick={onClose} size="sm" variant="outline">
        Fechar
      </SmoothButton>
    </>
  );
}
