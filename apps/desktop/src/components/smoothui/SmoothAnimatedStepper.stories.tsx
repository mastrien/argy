import type { Meta, StoryObj } from "@storybook/react";
import { SmoothAnimatedStepper } from "./SmoothAnimatedStepper";

const meta: Meta<typeof SmoothAnimatedStepper> = {
  title: "SmoothUI/SmoothAnimatedStepper",
  component: SmoothAnimatedStepper,
};

export default meta;
type Story = StoryObj<typeof SmoothAnimatedStepper>;

export const ActiveConversionPipeline: Story = {
  args: {
    steps: [
      {
        id: "probe",
        label: "Validar vídeo do Drive",
        detail: "video/mp4 • 28m14s",
        status: "completed",
      },
      {
        id: "temp-video",
        label: "Vídeo temporário baixado",
        detail: "tmp_drive_91c.mp4 (118 MB)",
        status: "completed",
      },
      {
        id: "extract",
        label: "Convertendo para MP3",
        detail: "320 kbps + capa embutida",
        status: "active",
      },
      {
        id: "cleanup",
        label: "Apagar vídeo temporário",
        detail: "Será removido ao concluir",
        status: "pending",
      },
    ],
  },
};

export const CancelledNonVideoDrive: Story = {
  args: {
    steps: [
      {
        id: "probe",
        label: "Validar link do Drive",
        detail: "Cancelado: application/pdf não é vídeo",
        status: "cancelled",
      },
      {
        id: "temp-video",
        label: "Download temporário",
        detail: "Não iniciado",
        status: "pending",
      },
      {
        id: "extract",
        label: "Extração de áudio",
        detail: "Cancelado",
        status: "cancelled",
      },
      {
        id: "cleanup",
        label: "Limpeza",
        detail: "Sem temporários criados",
        status: "completed",
      },
    ],
  },
};

export const ConversionErrorVertical: Story = {
  args: {
    orientation: "vertical",
    steps: [
      {
        id: "probe",
        label: "Validar vídeo do YouTube",
        detail: "Título e duração extraídos",
        status: "completed",
      },
      {
        id: "temp-video",
        label: "Baixar vídeo temporário",
        detail: "tmp_yt_33b.webm salvo",
        status: "completed",
      },
      {
        id: "extract",
        label: "Converter para FLAC",
        detail: "Erro no sidecar ffmpeg (exit code 1)",
        status: "error",
      },
      {
        id: "cleanup",
        label: "Apagar vídeo temporário",
        detail: "Temporário removido após falha",
        status: "completed",
      },
    ],
  },
};
