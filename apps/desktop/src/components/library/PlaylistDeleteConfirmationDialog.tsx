import { type MouseEvent, useEffect, useId, useRef, useState } from "react";
import {
  keepCurrentFocus,
  useModalDialogKeyboard,
} from "@/components/shared/useModalDialogKeyboard";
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

export function PlaylistDeleteConfirmationDialog({
  playlist,
  initialStep = "ask",
  onCancel,
  onConfirm,
}: PlaylistDeleteConfirmationDialogProps) {
  const [step, setStep] = useState<PlaylistDeleteStep>(initialStep);
  const cancelRef = useRef<HTMLButtonElement>(null);
  const isFinalStep = step === "confirm";
  const dialogRef = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const descriptionId = useId();
  useModalDialogKeyboard(dialogRef, onCancel);

  // Foco sempre volta para "Cancelar": Enter repetido não pode excluir.
  useEffect(() => {
    cancelRef.current?.focus();
  }, [step]);

  function handleBackdropClick(event: MouseEvent<HTMLDivElement>) {
    // detail > 1: resto do clique duplo na lixeira que abriu o diálogo.
    if (event.target === event.currentTarget && event.detail <= 1) {
      onCancel();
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
      onClick={handleBackdropClick}
      onMouseDown={keepCurrentFocus}
    >
      <div
        aria-describedby={descriptionId}
        aria-labelledby={titleId}
        aria-modal="true"
        className="w-full max-w-sm rounded-2xl border border-border bg-card p-5 shadow-xl"
        ref={dialogRef}
        role="alertdialog"
      >
        <h2 className="text-base font-semibold text-foreground" id={titleId}>
          {isFinalStep ? "Confirmar exclusão definitiva" : "Excluir playlist?"}
        </h2>
        <p
          className="mt-2 text-sm break-words text-muted-foreground"
          id={descriptionId}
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
