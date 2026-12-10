import { type MouseEvent, type RefObject, useEffect } from "react";

const FOCUSABLE = "button:not(:disabled), input:not(:disabled)";

function keepFocusInside(event: KeyboardEvent, dialog: HTMLElement) {
  const focusable = dialog.querySelectorAll<HTMLElement>(FOCUSABLE);
  const first = focusable[0];
  const last = focusable[focusable.length - 1];
  const edge = event.shiftKey ? first : last;
  if (dialog.contains(document.activeElement) && document.activeElement !== edge) {
    return;
  }
  event.preventDefault();
  (event.shiftKey ? last : first)?.focus();
}

/**
 * Esc cancela, Tab fica preso no diálogo e o foco volta a quem o abriu.
 * Chame antes do efeito de foco inicial, para registrar quem abriu.
 */
export function useModalDialogKeyboard(
  dialogRef: RefObject<HTMLElement | null>,
  onCancel: () => void,
) {
  useEffect(() => {
    const opener = document.activeElement;
    return () => {
      if (opener instanceof HTMLElement) {
        opener.focus();
      }
    };
  }, []);

  // No document: o foco pode estar fora do diálogo e o teclado ainda vale.
  useEffect(() => {
    function handleKeyDown(event: KeyboardEvent) {
      if (event.key === "Escape") {
        onCancel();
      } else if (event.key === "Tab" && dialogRef.current) {
        keepFocusInside(event, dialogRef.current);
      }
    }
    document.addEventListener("keydown", handleKeyDown);
    return () => document.removeEventListener("keydown", handleKeyDown);
  }, [dialogRef, onCancel]);
}

// Impede que o mousedown mova o foco: no texto, no fundo ou no 2º clique.
export function keepCurrentFocus(event: MouseEvent<HTMLElement>) {
  const onControl = (event.target as Element).closest("button, input, label") !== null;
  if (!onControl || event.detail > 1) {
    event.preventDefault();
  }
}
