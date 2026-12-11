import { type FormEvent, useEffect, useId, useRef, useState } from "react";
import {
  keepCurrentFocus,
  useModalDialogKeyboard,
} from "@/components/shared/useModalDialogKeyboard";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import {
  type LibraryMediaItem,
  MAX_METADATA_FIELD_CHARS,
  type MediaMetadataInput,
} from "@/domain/mediaCategorization";
import {
  formatPlaybackPaddingField,
  parsePlaybackTimestampSeconds,
  validatePlaybackPadding,
} from "@/domain/playbackPadding";

export interface MediaMetadataDialogProps {
  item: LibraryMediaItem;
  initialError?: string | null;
  initialSaving?: boolean;
  onClose: () => void;
  onSave: (input: MediaMetadataInput) => Promise<void>;
}

const FIELD_CLASS =
  "rounded-xl border border-border bg-background px-3 py-2 text-sm font-normal text-foreground outline-none focus:ring-2 focus:ring-ring disabled:opacity-60";

export function MediaMetadataDialog({
  item,
  initialError = null,
  initialSaving = false,
  onClose,
  onSave,
}: MediaMetadataDialogProps) {
  const [title, setTitle] = useState(item.title);
  const [author, setAuthor] = useState(item.author);
  const [start, setStart] = useState(formatPlaybackPaddingField(item.playbackStartSeconds));
  const [end, setEnd] = useState(formatPlaybackPaddingField(item.playbackEndSeconds));
  const [isSaving, setIsSaving] = useState(initialSaving);
  const [errorMessage, setErrorMessage] = useState(initialError);
  const dialogRef = useRef<HTMLFormElement>(null);
  const titleRef = useRef<HTMLInputElement>(null);
  const headingId = useId();
  // Enquanto grava não fecha: a edição continuaria sem ninguém ver o resultado.
  useModalDialogKeyboard(dialogRef, isSaving ? ignoreCancel : onClose);

  useEffect(() => {
    titleRef.current?.focus();
  }, []);

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (isSaving || !title.trim()) {
      return;
    }
    setIsSaving(true);
    setErrorMessage(null);
    try {
      const padding = validatePlaybackPadding(
        parsePlaybackTimestampSeconds(start) ?? 0,
        parsePlaybackTimestampSeconds(end),
        item.durationSeconds,
      );
      await onSave({ title, author, ...padding });
      onClose();
    } catch (error) {
      setErrorMessage(describeDesktopCommandError(error, "Falha ao salvar."));
      setIsSaving(false);
    }
  }

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4"
      onMouseDown={keepCurrentFocus}
    >
      <form
        aria-labelledby={headingId}
        aria-modal="true"
        className="flex w-full max-w-sm flex-col gap-3 rounded-2xl border border-border bg-card p-5 shadow-xl"
        onSubmit={(event) => void handleSubmit(event)}
        ref={dialogRef}
        role="dialog"
      >
        <h2 className="text-base font-semibold text-foreground" id={headingId}>
          Editar informações
        </h2>
        <label className="flex flex-col gap-1 text-xs font-medium text-foreground">
          Título
          <input
            className={FIELD_CLASS}
            disabled={isSaving}
            maxLength={MAX_METADATA_FIELD_CHARS}
            onChange={(event) => setTitle(event.target.value)}
            ref={titleRef}
            value={title}
          />
        </label>
        <label className="flex flex-col gap-1 text-xs font-medium text-foreground">
          {item.category === "podcast" ? "Coleção" : "Autor"}
          <input
            className={FIELD_CLASS}
            disabled={isSaving}
            maxLength={MAX_METADATA_FIELD_CHARS}
            onChange={(event) => setAuthor(event.target.value)}
            value={author}
          />
        </label>
        <div className="grid grid-cols-2 gap-3">
          <label className="flex min-w-0 flex-col gap-1 text-xs font-medium text-foreground">
            Início
            <input
              className={FIELD_CLASS}
              disabled={isSaving}
              onChange={(event) => setStart(event.target.value)}
              placeholder="0:00"
              value={start}
            />
          </label>
          <label className="flex min-w-0 flex-col gap-1 text-xs font-medium text-foreground">
            Fim
            <input
              className={FIELD_CLASS}
              disabled={isSaving}
              onChange={(event) => setEnd(event.target.value)}
              placeholder={formatDurationTimestamp(item.durationSeconds)}
              value={end}
            />
          </label>
        </div>
        <p className="text-xs text-muted-foreground">
          Corte de reprodução opcional (mm:ss ou segundos). Duração:{" "}
          {formatDurationTimestamp(item.durationSeconds)}.
        </p>
        {errorMessage ? (
          <SmoothAlert
            description={errorMessage}
            title="Não foi possível salvar"
            variant="destructive"
          />
        ) : null}
        <div className="mt-2 flex justify-end gap-2">
          <SmoothButton disabled={isSaving} onClick={onClose} size="sm" variant="ghost">
            Cancelar
          </SmoothButton>
          <SmoothButton
            color="accent"
            disabled={!title.trim()}
            loading={isSaving}
            size="sm"
            type="submit"
            variant="candy"
          >
            Salvar
          </SmoothButton>
        </div>
      </form>
    </div>
  );
}

function ignoreCancel() {}
