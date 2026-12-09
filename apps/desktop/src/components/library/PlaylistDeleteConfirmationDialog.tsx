import { type KeyboardEvent, type MouseEvent, useEffect, useRef, useState } from "react";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import type { PlaylistSummary } from "@/domain/mediaCategorization";

export type PlaylistDeleteStep = "ask" | "confirm";

export interface PlaylistDeleteConfirmationDialogProps {
  playlist: PlaylistSummary;
  initialStep?: PlaylistDeleteStep;
  onCancel: () => void;
  onConfirm: () => void;
}

function describePlaylistTrackCount(trackCount: number): string {
  if (trackCount === 0) {
    return "vazia";
  }
  return trackCount === 1 ? "1 faixa" : `${trackCount} faixas`;
}

function keepFocusInside(event: KeyboardEvent<HTMLDivElement>) {
  const buttons = event.currentTarget.querySelectorAll("button");
  const first = buttons[0];
  const last = buttons[buttons.length - 1];
  const edge = event.shiftKey ? first : last;
  if (document.activeElement !== edge) {
    return;
  }
  event.preventDefault();
  (event.shiftKey ? last : first)?.focus();
}

export function PlaylistDeleteConfirmationDialog({
  playlist,
  initialStep = "ask",
  onCancel,
  onConfirm,
}: PlaylistDeleteConfirmationDialogProps) {
  const [step, setStep] = useState<PlaylistDeleteStep>(initialStep);
  const cancelRef = useRef<HTMLButtonElement>(null);
  const isFinalStep = step === "confirm";

  // Foco sempre volta para "Cancelar": Enter repetido não pode excluir.
  useEffect(() => {
    cancelRef.current?.focus();
  }, [step]);

  function handleKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    if (event.key === "Escape") {
      onCancel();
    } else if (event.key === "Tab") {
      keepFocusInside(event);
    }
  }

  function handleProceed(event: MouseEvent<HTMLButtonElement>) {
    // O segundo clique de um clique duplo cairia no botão da etapa final.
    if (event.detail > 1) {
      return;
    }
    if (isFinalStep) {
      onConfirm();
    } else {
      setStep("confirm");
    }
  }

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4"
      onKeyDown={handleKeyDown}
    >
      <div
        aria-describedby="playlist-delete-description"
        aria-labelledby="playlist-delete-title"
        aria-modal="true"
        className="w-full max-w-sm rounded-2xl border border-border bg-card p-5 shadow-xl"
        role="alertdialog"
      >
        <h2 className="text-base font-semibold text-foreground" id="playlist-delete-title">
          {isFinalStep ? "Confirmar exclusão definitiva" : "Excluir playlist?"}
        </h2>
        <p
          className="mt-2 text-sm break-words text-muted-foreground"
          id="playlist-delete-description"
        >
          {isFinalStep
            ? `Tem certeza que deseja excluir "${playlist.name}" (${describePlaylistTrackCount(playlist.trackCount)})? Esta ação não pode ser desfeita.`
            : `Deseja excluir a playlist "${playlist.name}"? As músicas continuam salvas na sua biblioteca.`}
        </p>
        <div className="mt-5 flex justify-end gap-2">
          <SmoothButton onClick={onCancel} ref={cancelRef} size="sm" variant="ghost">
            Cancelar
          </SmoothButton>
          <SmoothButton
            color="destructive"
            onClick={handleProceed}
            size="sm"
            variant={isFinalStep ? "destructive" : "soft"}
          >
            {isFinalStep ? "Excluir playlist" : "Continuar"}
          </SmoothButton>
        </div>
      </div>
    </div>
  );
}
