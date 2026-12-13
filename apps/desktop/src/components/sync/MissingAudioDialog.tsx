import { type MouseEvent, useEffect, useId, useRef } from "react";
import {
  keepCurrentFocus,
  useModalDialogKeyboard,
} from "@/components/shared/useModalDialogKeyboard";
import { SmoothButton } from "@/components/smoothui/SmoothButton";

export type MissingAudioStep = "ask" | "sending" | "sent" | "failed";

export interface MissingAudioDialogProps {
  title: string;
  step: MissingAudioStep;
  errorMessage?: string | null;
  onRequest: () => void;
  onClose: () => void;
}

export function MissingAudioDialog({
  title,
  step,
  errorMessage,
  onRequest,
  onClose,
}: MissingAudioDialogProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  const closeRef = useRef<HTMLButtonElement>(null);
  const titleId = useId();
  const descriptionId = useId();
  useModalDialogKeyboard(dialogRef, onClose);

  useEffect(() => {
    closeRef.current?.focus();
  }, []);

  function handleBackdropClick(event: MouseEvent<HTMLDivElement>) {
    if (event.target === event.currentTarget && event.detail <= 1) onClose();
  }

  const description = {
    ask: `"${title}" ainda não está neste computador. O celular envia o arquivo quando o Argy estiver aberto nele, na mesma rede.`,
    sending: `Pedindo "${title}" ao celular...`,
    sent: `Pedido feito. Acompanhe "${title}" em Downloads.`,
    failed: errorMessage ?? "Não foi possível pedir ao celular.",
  }[step];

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
          Faixa só no celular
        </h2>
        <p
          aria-live="polite"
          className={`mt-2 text-sm break-words ${step === "failed" ? "text-destructive" : "text-muted-foreground"}`}
          id={descriptionId}
        >
          {description}
        </p>
        <div className="mt-5 flex justify-end gap-2">
          <SmoothButton onClick={onClose} ref={closeRef} size="sm" variant="ghost">
            {step === "sent" ? "Fechar" : "Cancelar"}
          </SmoothButton>
          {step === "sent" ? null : (
            <SmoothButton
              color="accent"
              disabled={step === "sending"}
              onClick={onRequest}
              size="sm"
              variant="candy"
            >
              Pedir ao celular
            </SmoothButton>
          )}
        </div>
      </div>
    </div>
  );
}
