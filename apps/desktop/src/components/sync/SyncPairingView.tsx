import { RefreshCw, Smartphone } from "lucide-react";
import { useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import type { SyncPairing, SyncStatus } from "@/domain/syncStatus";

export interface SyncPairingViewProps {
  /** `null` enquanto carrega (ou quando a leitura falhou). */
  status: SyncStatus | null;
  isBusy?: boolean;
  errorMessage?: string | null;
  /** Abre já na confirmação de troca do código. */
  defaultIsConfirming?: boolean;
  onToggle: (isEnabled: boolean) => void;
  onResetPairing: () => void;
}

export function SyncPairingView({
  status,
  isBusy = false,
  errorMessage = null,
  defaultIsConfirming = false,
  onToggle,
  onResetPairing,
}: SyncPairingViewProps) {
  const isListening = status !== null && status.port !== null;

  return (
    <section
      aria-labelledby="sync-pairing-title"
      className="flex flex-col gap-4 rounded-2xl border border-border bg-card p-5"
    >
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="flex items-center gap-2 text-base font-semibold" id="sync-pairing-title">
            <Smartphone className="size-4" /> Sincronizar com o celular
          </h2>
          <p className="text-xs text-muted-foreground">
            Pela rede local, enquanto o Argy estiver aberto neste computador.
          </p>
        </div>
        {status ? (
          <SmoothButton
            disabled={isBusy}
            onClick={() => onToggle(!isListening)}
            size="sm"
            variant={isListening ? "outline" : "default"}
          >
            {isListening ? "Desligar" : "Ligar"}
          </SmoothButton>
        ) : null}
      </header>

      {errorMessage ? (
        <SmoothAlert title={errorMessage} variant="destructive" />
      ) : null}

      <SyncPairingBody
        defaultIsConfirming={defaultIsConfirming}
        isBusy={isBusy}
        isLoading={status === null && !errorMessage}
        onResetPairing={onResetPairing}
        status={status}
      />
    </section>
  );
}

function SyncPairingBody({
  status,
  isLoading,
  isBusy,
  defaultIsConfirming,
  onResetPairing,
}: {
  defaultIsConfirming: boolean;
  status: SyncStatus | null;
  isLoading: boolean;
  isBusy: boolean;
  onResetPairing: () => void;
}) {
  if (isLoading) {
    return <p className="text-sm text-muted-foreground">Carregando…</p>;
  }
  if (status === null) {
    return null;
  }
  if (status.port === null) {
    return status.isEnabled ? (
      <SmoothAlert
        description="Outro programa pode estar usando a porta. Toque em Ligar para tentar de novo."
        title="A sincronização não conseguiu abrir a rede."
        variant="warning"
      />
    ) : (
      <p className="text-sm text-muted-foreground">Desligada: nada fica exposto na rede.</p>
    );
  }
  if (status.pairing === null) {
    return (
      <SmoothAlert
        description="Conecte o computador à rede Wi-Fi ou cabo do celular e abra esta tela de novo."
        title="Nenhuma rede local encontrada."
        variant="warning"
      />
    );
  }
  return (
    <SyncPairingCode
      defaultIsConfirming={defaultIsConfirming}
      isBusy={isBusy}
      onReset={onResetPairing}
      pairing={status.pairing}
    />
  );
}

function SyncPairingCode({
  pairing,
  isBusy,
  onReset,
  defaultIsConfirming,
}: {
  defaultIsConfirming: boolean;
  pairing: SyncPairing;
  isBusy: boolean;
  onReset: () => void;
}) {
  const [isConfirming, setIsConfirming] = useState(defaultIsConfirming);

  return (
    <div className="flex flex-wrap gap-5">
      <img
        alt="Código QR para parear o celular"
        className="size-56 rounded-lg bg-white p-2"
        src={`data:image/svg+xml;charset=utf-8,${encodeURIComponent(pairing.qrSvg)}`}
      />
      <div className="flex min-w-56 flex-1 flex-col gap-3 text-sm">
        <p>No app do celular, abra a sincronização e aponte a câmera para o código.</p>
        <p className="text-xs text-muted-foreground">{pairing.urls.join(" · ")}</p>
        <p className="text-xs text-muted-foreground">
          Quem vir este código pode ler e alterar sua biblioteca. O tráfego não é
          criptografado: use só em uma rede sua. O Windows pode pedir para liberar o Argy no
          firewall.
        </p>
        {isConfirming ? (
          <div className="flex flex-wrap items-center gap-2">
            <span className="text-xs">O celular pareado precisará ler o novo código.</span>
            <SmoothButton
              disabled={isBusy}
              onClick={() => {
                setIsConfirming(false);
                onReset();
              }}
              size="xs"
              variant="default"
            >
              Trocar código
            </SmoothButton>
            <SmoothButton onClick={() => setIsConfirming(false)} size="xs" variant="ghost">
              Cancelar
            </SmoothButton>
          </div>
        ) : (
          <SmoothButton
            className="self-start"
            disabled={isBusy}
            onClick={() => setIsConfirming(true)}
            size="sm"
            variant="outline"
          >
            <RefreshCw /> Gerar novo código
          </SmoothButton>
        )}
      </div>
    </div>
  );
}
