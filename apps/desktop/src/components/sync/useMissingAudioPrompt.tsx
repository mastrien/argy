import { useCallback, useState } from "react";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { SyncPort } from "@/services/syncPort";
import { MissingAudioDialog, type MissingAudioStep } from "./MissingAudioDialog";

interface MissingAudioPrompt {
  id: string;
  title: string;
  step: MissingAudioStep;
  errorMessage?: string;
}

/** Ao tentar tocar uma faixa sem áudio: avisa e oferece pedir ao celular. */
export function useMissingAudioPrompt(syncPort: SyncPort) {
  const [prompt, setPrompt] = useState<MissingAudioPrompt | null>(null);
  const open = useCallback(
    (item: Pick<LibraryMediaItem, "id" | "title">) =>
      setPrompt({ id: item.id, title: item.title, step: "ask" }),
    [],
  );
  const close = useCallback(() => setPrompt(null), []);

  async function request(asked: MissingAudioPrompt) {
    // Fechado ou trocado enquanto o pedido ia: a resposta não reabre nada.
    const settle = (next: Partial<MissingAudioPrompt>) =>
      setPrompt((shown) => (shown?.id === asked.id ? { ...shown, ...next } : shown));
    settle({ step: "sending" });
    try {
      await syncPort.requestPeerTrack(asked.id);
      settle({ step: "sent" });
    } catch (error) {
      settle({
        step: "failed",
        errorMessage: describeDesktopCommandError(error, "Não foi possível pedir ao celular."),
      });
    }
  }

  const dialog = prompt ? (
    <MissingAudioDialog
      errorMessage={prompt.errorMessage}
      key={prompt.id}
      onClose={close}
      onRequest={() => void request(prompt)}
      step={prompt.step}
      title={prompt.title}
    />
  ) : null;

  return { open, dialog };
}
