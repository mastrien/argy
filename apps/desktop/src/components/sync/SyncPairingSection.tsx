import { useCallback, useEffect, useState } from "react";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import type { SyncStatus } from "@/domain/syncStatus";
import type { SyncPort } from "@/services/syncPort";
import { SyncPairingView } from "./SyncPairingView";

export function SyncPairingSection({ syncPort }: { syncPort: SyncPort }) {
  const [status, setStatus] = useState<SyncStatus | null>(null);
  const [isBusy, setIsBusy] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const run = useCallback(
    async (action: () => Promise<SyncStatus>, fallback: string) => {
      setIsBusy(true);
      setErrorMessage(null);
      try {
        setStatus(await action());
      } catch (error) {
        setErrorMessage(describeDesktopCommandError(error, fallback));
        // A falha pode ter mudado o estado no PC: mostra o que vale agora.
        setStatus(await syncPort.getStatus().catch(() => null));
      }
      setIsBusy(false);
    },
    [syncPort],
  );

  useEffect(() => {
    void run(() => syncPort.getStatus(), "Falha ao ler a sincronização.");
  }, [run, syncPort]);

  return (
    <SyncPairingView
      errorMessage={errorMessage}
      isBusy={isBusy}
      onResetPairing={() =>
        void run(() => syncPort.resetPairing(), "Falha ao trocar o código.")
      }
      onToggle={(isEnabled) =>
        void run(() => syncPort.setEnabled(isEnabled), "Falha ao mudar a sincronização.")
      }
      status={status}
    />
  );
}
