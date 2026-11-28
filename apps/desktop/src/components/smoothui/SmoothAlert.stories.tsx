import type { Meta, StoryObj } from "@storybook/react";
import { RefreshCw } from "lucide-react";
import { SmoothAlert } from "./SmoothAlert";
import { SmoothButton } from "./SmoothButton";

const meta: Meta<typeof SmoothAlert> = {
  title: "SmoothUI/SmoothAlert",
  component: SmoothAlert,
};

export default meta;
type Story = StoryObj<typeof SmoothAlert>;

export const UpdateAvailableWithAction: Story = {
  args: {
    variant: "info",
    title: "Nova versão do Argy disponível (v0.2.0)",
    description:
      "Publicada via GitHub Releases. Deseja baixar e instalar agora?",
    action: (
      <SmoothButton color="accent" prefix={<RefreshCw />} size="sm" variant="candy">
        Atualizar
      </SmoothButton>
    ),
  },
};

export const GoogleDriveValidationError: Story = {
  args: {
    variant: "destructive",
    title: "Download cancelado: o link do Google Drive não é um vídeo",
    description:
      "MIME detectado: application/pdf. Apenas arquivos de vídeo públicos podem ser convertidos em áudio.",
  },
};

export const TempVideoDeletedSuccess: Story = {
  args: {
    variant: "success",
    title: "Áudio salvo e vídeo temporário apagado",
    description:
      "Temporário temp-drive-81f.mp4 removido com confirmação registrada no histórico.",
  },
};

export const LargeDriveVirusConfirmationWarning: Story = {
  args: {
    variant: "warning",
    title: "Arquivo do Google Drive acima de 100 MB",
    description:
      "Confirmando token de verificação de vírus antes de iniciar o download temporário.",
  },
};
