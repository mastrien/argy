import { RefreshCw, RotateCcw } from "lucide-react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { SmoothProgressBar } from "@/components/smoothui/SmoothProgressBar";
import {
  computeUpdateProgressPercent,
  type DesktopUpdateInfo,
  type DesktopUpdateState,
} from "@/domain/desktopUpdateModel";

export interface DesktopUpdateNotificationBannerProps {
  state: DesktopUpdateState;
  onInstallUpdate: () => void;
  onRelaunchApp: () => void;
  onRetryCheck: () => void;
  onDismiss: () => void;
}

function renderAvailableUpdateAlert(
  updateInfo: DesktopUpdateInfo,
  onInstallUpdate: () => void,
  onDismiss: () => void,
) {
  const notes = updateInfo.releaseNotes?.trim();
  return (
    <SmoothAlert
      action={
        <div className="flex items-center gap-1.5">
          <SmoothButton
            color="accent"
            onClick={onInstallUpdate}
            prefix={<RefreshCw />}
            size="sm"
            variant="candy"
          >
            Atualizar
          </SmoothButton>
          <SmoothButton onClick={onDismiss} size="xs" variant="ghost">
            Depois
          </SmoothButton>
        </div>
      }
      description={
        notes
          ? `Versão v${updateInfo.availableVersion} disponível — ${notes}`
          : `Nova versão v${updateInfo.availableVersion} publicada no GitHub Releases.`
      }
      title="Atualização disponível para o Argy Desktop"
      variant="info"
    />
  );
}

function renderProgressBanner(state: DesktopUpdateState) {
  const isInstalling = state.phase === "installing";
  const percent = isInstalling
    ? 100
    : computeUpdateProgressPercent(state.downloadedBytes, state.totalBytes);
  const label = isInstalling
    ? "Instalando atualização do Argy Desktop..."
    : `Baixando atualização v${state.updateInfo?.availableVersion ?? ""} (${percent}%)`;

  return (
    <div className="rounded-xl border border-brand/30 bg-brand/10 p-3.5">
      <SmoothProgressBar
        indeterminate={isInstalling}
        label={label}
        showPercentage
        tone="brand"
        value={percent}
      />
    </div>
  );
}

export function DesktopUpdateNotificationBanner({
  state,
  onInstallUpdate,
  onRelaunchApp,
  onRetryCheck,
  onDismiss,
}: DesktopUpdateNotificationBannerProps) {
  if (state.isDismissed || state.phase === "idle") {
    return null;
  }

  if (state.phase === "checking" && state.checkSource === "manual") {
    return (
      <SmoothAlert
        description="Consultando GitHub Releases para verificar novas versões do Argy Desktop."
        title="Verificando atualizações..."
        variant="info"
      />
    );
  }

  if (state.phase === "up-to-date" && state.checkSource === "manual") {
    return (
      <SmoothAlert
        action={
          <SmoothButton onClick={onDismiss} size="xs" variant="ghost">
            Dispensar
          </SmoothButton>
        }
        description="Você já está utilizando a versão mais recente do Argy Desktop."
        title="Argy atualizado"
        variant="success"
      />
    );
  }

  if (state.phase === "available" && state.updateInfo) {
    return renderAvailableUpdateAlert(state.updateInfo, onInstallUpdate, onDismiss);
  }

  if (state.phase === "downloading" || state.phase === "installing") {
    return renderProgressBanner(state);
  }

  if (state.phase === "ready-to-restart") {
    return (
      <SmoothAlert
        action={
          <SmoothButton
            color="accent"
            onClick={onRelaunchApp}
            prefix={<RotateCcw />}
            size="sm"
            variant="candy"
          >
            Reiniciar para concluir
          </SmoothButton>
        }
        description={`A versão v${state.updateInfo?.availableVersion ?? ""} foi instalada e está pronta para iniciar.`}
        title="Atualização pronta para reiniciar"
        variant="success"
      />
    );
  }

  if (state.phase === "error") {
    return (
      <SmoothAlert
        action={
          <div className="flex items-center gap-1.5">
            <SmoothButton onClick={onRetryCheck} size="xs" variant="outline">
              Tentar novamente
            </SmoothButton>
            <SmoothButton onClick={onDismiss} size="xs" variant="ghost">
              Dispensar
            </SmoothButton>
          </div>
        }
        description={
          state.errorMessage ??
          "Não foi possível concluir a verificação de atualizações."
        }
        title="Erro ao atualizar o Argy Desktop"
        variant="destructive"
      />
    );
  }

  return null;
}
