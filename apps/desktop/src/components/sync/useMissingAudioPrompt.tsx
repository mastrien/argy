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

/** Um pedido ainda a caminho não se oferece de novo. */
async function initialStep(syncPort: SyncPort, mediaId: string): Promise<MissingAudioStep> {
  try {
    const { requests } = await syncPort.getPeerOverview();
    const open = requests.some(
      (request) =>
        request.id === mediaId &&
        (request.status === "pending" || request.status === "receiving"),
    );
    return open ? "requested" : "ask";
  } catch {
    // Sem a lista, o próprio pedido ainda diz se pode ser feito.
    return "ask";
  }
}

/** Ao tentar tocar uma faixa sem áudio: avisa e oferece pedir ao celular. */
export function useMissingAudioPrompt(syncPort: SyncPort) {
  const [prompt, setPrompt] = useState<MissingAudioPrompt | null>(null);
  const close = useCallback(() => setPrompt(null), []);
  // Fechado ou trocado enquanto a resposta vinha: ela não reabre nada.
  const settleFor = useCallback(
    (id: string, next: Partial<MissingAudioPrompt>) =>
      setPrompt((shown) => (shown?.id === id ? { ...shown, ...next } : shown)),
    [],
  );
  const open = useCallback(
    async (item: Pick<LibraryMediaItem, "id" | "title">) => {
      setPrompt({ id: item.id, title: item.title, step: "checking" });
      settleFor(item.id, { step: await initialStep(syncPort, item.id) });
    },
    [settleFor, syncPort],
  );

  async function request(asked: MissingAudioPrompt) {
    const settle = (next: Partial<MissingAudioPrompt>) => settleFor(asked.id, next);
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

  return { open: (item: Pick<LibraryMediaItem, "id" | "title">) => void open(item), dialog };
}
